import DocumentMessages
import DocumentRecords
import Foundation

public protocol DocumentVectorRenderer {
    associatedtype Image

    func decode(_ data: Data) -> Image?
    func prepare(_ svg: Data) -> Data?
    func render(prepared: Data, size: CGSize, scale: CGFloat) -> Image?
    func resize(_ image: Image, to size: CGSize) -> Image?
    func size(of image: Image) -> CGSize
    func raster(_ image: Image) -> DocumentImagePreview?
}

public enum DocumentVectorPreview {
    public static func render<Renderer: DocumentVectorRenderer>(_ request: DocumentVectorRequest, with renderer: Renderer) -> DocumentImagePreview? {
        let input = request.input
        switch request.kind {
        case .favicon:
            return preview(image(input, with: renderer), with: renderer)
        case .sizedImage:
            return preview(image(input, with: renderer).flatMap { renderer.resize($0, to: input.size) }, with: renderer)
        case .preparedSVG:
            guard DocumentSVGPreflight.isValid(prepared: input.data) else { return nil }
            return renderer.render(prepared: input.data, size: input.size, scale: input.scale).flatMap(renderer.raster)
        case .boundedImage:
            return nil
        }
    }

    public static func renderSVG<Renderer: DocumentVectorRenderer>(_ input: DocumentFaviconInput, with renderer: Renderer) -> Renderer.Image? {
        guard input.isValid, input.allowSVG, DocumentSVGPreflight.isAcceptable(input.data), let prepared = renderer.prepare(input.data), DocumentSVGPreflight.isRenderable(prepared: prepared) else { return nil }
        return renderer.render(prepared: prepared, size: input.size, scale: input.scale)
    }

    private static func image<Renderer: DocumentVectorRenderer>(_ input: DocumentFaviconInput, with renderer: Renderer) -> Renderer.Image? {
        renderer.decode(input.data) ?? renderSVG(input, with: renderer)
    }

    private static func preview<Renderer: DocumentVectorRenderer>(_ image: Renderer.Image?, with renderer: Renderer) -> DocumentImagePreview? {
        guard let image else { return nil }
        let size = renderer.size(of: image)
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0, size.width <= 8192, size.height <= 8192, let raster = renderer.raster(image) else { return nil }
        let preview = DocumentImagePreview(data: raster.data, width: raster.width, height: raster.height, size: size)
        return preview.isValid ? preview : nil
    }
}
