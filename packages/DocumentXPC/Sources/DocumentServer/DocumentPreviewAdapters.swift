import AppKit
import DocumentMessages
import DocumentPreviewCore
import DocumentXPC
import PDFKit
import Svg
import Vision

extension CoreGraphics.CGImage: DocumentPreviewCore.DocumentRaster {}

struct DocumentPicture: DocumentPageSource {
    private let data: Data
    private let source: NSImage
    private let representation: NSPDFImageRep?

    init?(data: Data) {
        guard let source = NSImage(data: data) else { return nil }
        self.data = data
        self.source = source
        representation = source.representations.first as? NSPDFImageRep
    }

    var pageCount: Int? { representation?.pageCount }
    var isBitmap: Bool { source.representations.first is NSBitmapImageRep }
    var size: CGSize { source.size }

    func select(_ page: Int) {
        guard let representation, representation.currentPage != page else { return }
        representation.currentPage = page
        source.size = representation.size
    }

    func image(scale: CGFloat?) -> CGImage? {
        guard let scale else { return source.cgImage(forProposedRect: nil, context: nil, hints: nil) }
        var rect = CGRect(origin: .zero, size: source.size)
        return source.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
    }

    func content(page: Int, includeText: Bool) -> (text: String, size: CGSize)? {
        if includeText {
            guard let page = PDFDocument(data: data)?.page(at: page) else { return nil }
            return (page.string ?? "", page.bounds(for: .mediaBox).size)
        }
        guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider), document.numberOfPages == pageCount, let page = document.page(at: page + 1) else { return nil }
        return ("", page.getBoxRect(.mediaBox).size)
    }
}

struct DocumentImageRenderer: DocumentVectorRenderer {
    func decode(_ data: Data) -> NSImage? { NSImage(data: data) }
    func prepare(_ svg: Data) -> Data? { prepareSvgImage(svg) }
    func size(of image: NSImage) -> CGSize { image.size }

    func render(prepared: Data, size: CGSize, scale: CGFloat) -> NSImage? {
        createPreparedSvgImage(prepared, size, .clear, scale).map { NSImage(cgImage: $0, size: size) }
    }

    func resize(_ image: NSImage, to size: CGSize) -> NSImage? {
        guard let representation = image.bestRepresentation(for: CGRect(origin: .zero, size: size), context: nil, hints: nil) else { return nil }
        let resized = NSImage(size: size)
        resized.addRepresentation(representation)
        return resized
    }

    func raster(_ image: NSImage) -> DocumentImagePreview? {
        image.cgImage(forProposedRect: nil, context: nil, hints: nil).flatMap { DocumentImagePreview(image: $0, size: CGSize(width: $0.width, height: $0.height)) }
    }
}

enum DocumentPixelSource {
    case surface(IOSurface, colorSpace: CGColorSpace? = nil)
    case mapped(NSData, offset: Int, width: Int, height: Int, bytesPerRow: Int, bgra: Bool)

    func snapshot() -> DocumentPixelSource? {
        guard case let .mapped(pixels, offset, width, height, bytesPerRow, bgra) = self else { return self }
        guard DocumentRecognitionPixels.valid(pixels, offset: offset, width: width, height: height, bytesPerRow: bytesPerRow) else { return nil }
        return .mapped(pixels.copy() as! NSData, offset: offset, width: width, height: height, bytesPerRow: bytesPerRow, bgra: bgra)
    }

    func makeImage() -> CGImage? {
        switch self {
        case let .surface(surface, colorSpace):
            return DocumentSurfaceImage.make(surface, colorSpace: colorSpace ?? CGColorSpaceCreateDeviceRGB())
        case let .mapped(pixels, offset, width, height, bytesPerRow, bgra):
            return DocumentSurfaceImage.make(pixels: pixels, offset: offset, width: width, height: height, bytesPerRow: bytesPerRow, bgra: bgra)
        }
    }

    @available(macOS 10.15, *)
    func makePixelBuffer() -> CVPixelBuffer? {
        switch self {
        case let .surface(surface, _):
            return DocumentSurfaceImage.makePixelBuffer(surface)
        case let .mapped(pixels, offset, width, height, bytesPerRow, bgra):
            guard let surface = DocumentLimits.makeSurface(width: width, height: height, clear: false, bgra: bgra),
                  DocumentReceivedPDFWire.initializePixels(source: pixels, offset: offset, sourceRow: bytesPerRow, surface: surface, activeRow: width * 4) else { return nil }
            return DocumentSurfaceImage.makePixelBuffer(surface)
        }
    }
}

extension DocumentPreviewProviders where Pixels == DocumentPixelSource, Lifted == IOSurface {
    static func native(runtime: Any?) -> DocumentPreviewProviders {
        var recognition: Recognition?
        var subject: Subject?
        if #available(macOS 10.15, *) {
            recognition = { pixels, mode, context in
                DocumentParser.recognize(pixels, mode: mode, progress: context.progress, register: context.registerRequests, runtime: runtime as? DocumentRecognitionRuntime)
            }
        }
        if #available(macOS 14.0, *) {
            subject = { pixels, point, context in
                DocumentSubjectLifting.reply(image: pixels.makeImage(), point: point, register: context.registerRequests)
            }
        }
        return DocumentPreviewProviders(page: pages(DocumentPicture.self) { DocumentNaturalWire.encode(metadata: $0, image: $1) }, vector: vectors(DocumentImageRenderer()), recognition: recognition, subject: subject)
    }
}

extension DocumentPreviewContext {
    func registerRequests(_ requests: [VNRequest]) {
        register(requests.isEmpty ? nil : { cancelVisionRequests(requests) })
    }
}

func cancelVisionRequests(_ requests: [VNRequest]) {
    if #available(macOS 10.15, *) {
        requests.forEach { $0.cancel() }
    }
}
