import AppKit
import XCTest

final class LineTests: XCTestCase {
    func testTheNewLineInATestTarget() {
        let view = NSView()
        view.appearance = NSAppearance(named: .darkAqua)
        XCTAssertEqual(view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]), .darkAqua)
    }
}
