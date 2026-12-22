import AppKit
import LoomTelegram
import LoomUI

@available(macOS 12, *)
public protocol SpoilerEffect: AnyObject {
    var nsView: NSView { get }
    func update(size: CGSize, color: NSColor, lineRects: [CGRect], wordRects: [CGRect])
    func dissolve(explodingAt _: CGPoint?, completion: @escaping () -> Void)
}

@available(macOS 12, *)
final class DefaultSpoilerEffect: SpoilerEffect {
    private static let document = RichEditorLoom.requiredDocument("rich.editor.spoiler-cover")

    private let view: LoomView

    var nsView: NSView { view }

    init(frame: NSRect) {
        view = LoomView(document: Self.document, frame: frame, trust: .app, startsSources: false, rendersInitially: false, usesContextInk: true)
        view.backgroundToken = "clear"
        view.acceptsFocus = false
        view.hostHitTest = { _, _ in nil }
        view.hostAccessibilityHitTest = { _, _ in nil }
    }

    func update(size: CGSize, color: NSColor, lineRects: [CGRect], wordRects: [CGRect]) {
        var fillColor = NSColor.clear.cgColor
        view.effectiveAppearance.performAsCurrentDrawingAppearance { fillColor = color.withAlphaComponent(1).cgColor }
        view.performPresentationUpdate {
            if view.frame.size != size { view.setFrameSize(size) }
            if view.theme.colors["editorSpoiler"] != fillColor { view.theme.colors["editorSpoiler"] = fillColor }
            view.runtime.handle("updateCover", [lineRects.map(DocumentFrame.init).loomValue, wordRects.map(DocumentFrame.init).loomValue])
            view.updateNow()
        }
    }

    func dissolve(explodingAt _: CGPoint?, completion: @escaping () -> Void) {
        view.runtime.handle("dissolve")
        guard let duration = view.runtime.value(of: "duration")?.asDouble, duration > 0 else {
            completion()
            return
        }
        let view = self.view
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            view.animator().alphaValue = 0
        }, completionHandler: { [weak view] in
            view?.removeFromSuperview()
            completion()
        })
    }
}
