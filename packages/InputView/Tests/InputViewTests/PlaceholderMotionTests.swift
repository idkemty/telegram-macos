import AppKit
import LoomUI
import XCTest
@testable import InputView

final class PlaceholderMotionTests: XCTestCase {
    private var window: NSWindow!
    private var input: ChatInputTextView!
    private var original = Set<ObjectIdentifier>()

    override func setUpWithError() throws {
        input = ChatInputTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 40))
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 40), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(input.scrollView)
        original = Set(try container().subviews.map(ObjectIdentifier.init))
        input.placeholderString = LoomCoreTextBackend.Label(input: NSAttributedString(string: "Message", attributes: [.font: NSFont.systemFont(ofSize: 14)]))
    }

    override func tearDown() {
        window.close()
        window = nil
        input = nil
    }

    func testTheExitFadesEaseOutAndSlidesEaseInOutInBothDirections() throws {
        for (rightToLeft, slide) in [(false, CGFloat(20)), (true, -20)] {
            input.rightToLeftInterface = rightToLeft
            type("a")
            let leaving = try XCTUnwrap(animations("retire", "retireDrift").first)
            let fade = try XCTUnwrap(leaving["retire"] as? CABasicAnimation)
            XCTAssertEqual(fade.keyPath, "opacity")
            XCTAssertEqual((fade.toValue as? NSNumber)?.doubleValue, 0)
            XCTAssertEqual(fade.duration, 0.2)
            XCTAssertEqual(fade.timingFunction, CAMediaTimingFunction(name: .easeOut))
            let drift = try XCTUnwrap(leaving["retireDrift"] as? CABasicAnimation)
            XCTAssertEqual((drift.toValue as? NSValue)?.pointValue, CGPoint(x: slide, y: 0))
            XCTAssertEqual(drift.duration, 0.2)
            XCTAssertEqual(drift.timingFunction, CAMediaTimingFunction(name: .easeInEaseOut))
            settle()
            type("")
            settle()
        }
    }

    func testALabelShownDuringAnExitStaysAndAHiddenOneIsRemoved() throws {
        type("a")
        type("")
        settle()
        XCTAssertEqual(try visibleLabels(), 1)

        type("b")
        type("")
        type("c")
        settle()
        XCTAssertEqual(try visibleLabels(), 0)

        type("")
        settle()
        XCTAssertEqual(try visibleLabels(), 1)
    }

    private func container() throws -> NSView { try XCTUnwrap(input.scrollView.documentView) }

    private func type(_ text: String) {
        input.textView.insertText(text, replacementRange: NSRange(location: 0, length: input.textView.textStorage?.length ?? 0))
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.35)) }

    private func layers() throws -> [CALayer] {
        func all(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(all) }
        return try container().subviews.filter { !original.contains(ObjectIdentifier($0)) }.compactMap(\.layer).flatMap(all)
    }

    private func animations(_ keys: String...) throws -> [[String: CAAnimation]] {
        try layers().compactMap { layer in
            let found = Dictionary(uniqueKeysWithValues: keys.compactMap { key in layer.animation(forKey: key).map { (key, $0) } })
            return found.count == keys.count ? found : nil
        }
    }

    private func visibleLabels() throws -> Int {
        try container().subviews.filter { !original.contains(ObjectIdentifier($0)) }.compactMap { $0.layer?.sublayers?.first }
            .flatMap { $0.sublayers ?? [] }.filter { $0.opacity > 0 && !$0.bounds.isEmpty }.count
    }
}
