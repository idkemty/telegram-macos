import DocumentMessages
import DocumentPreviewCore
import DocumentXPC
import Foundation
import IOSurface
import Vision

extension CoreGraphics.CGImage: DocumentPreviewCore.DocumentRaster {}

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
