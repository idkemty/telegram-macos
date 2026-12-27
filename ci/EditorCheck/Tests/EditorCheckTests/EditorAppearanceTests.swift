import AppKit
@testable import EditorCheck
import XCTest

final class EditorAppearanceTests: XCTestCase {
    private final class Rules: PlatformTextLineRules {
        func adjustLine(_ rect: inout CGRect, at index: Int, in text: NSAttributedString) {}
        func spacing(at index: Int, before: Bool, in text: NSAttributedString) -> CGFloat { 0 }
    }
    private let rules = Rules()

    private func field(in name: NSAppearance.Name) -> (NSWindow, MacTextEditor) {
        _ = NSApplication.shared
        let size = CGSize(width: 300, height: 80)
        let editor = MacTextEditors().makeEditor(size: size, attributes: [:], rules: rules) as! MacTextEditor
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: name)
        editor.view.frame = CGRect(origin: .zero, size: size)
        window.contentView?.addSubview(editor.view)
        return (window, editor)
    }

    private func look(_ editor: MacTextEditor) -> NSAppearance.Name? { editor.view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) }

    /// The lines of EditingSessionEditorAPITests, without the session around the field.
    func testTheLinesOfTheChangedTest() {
        let editor = MacTextEditors().makeEditor(size: CGSize(width: 300, height: 80), attributes: [:], rules: rules) as! MacTextEditor
        editor.appearance = .dark
        XCTAssertEqual(editor.appearance, .dark)
        XCTAssertEqual(editor.view.appearance?.name, PlatformAppearance.dark.nsAppearance.name)
        XCTAssertEqual(editor.view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]), .darkAqua)
    }

    func testADarkFieldInALightWindow() {
        let (window, editor) = field(in: .aqua)
        XCTAssertEqual(look(editor), .aqua)
        editor.appearance = .dark
        XCTAssertEqual(look(editor), .darkAqua)
        XCTAssertEqual(window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]), .aqua)
    }

    func testALightFieldInADarkWindow() {
        let (window, editor) = field(in: .darkAqua)
        XCTAssertEqual(look(editor), .darkAqua)
        editor.appearance = .light
        XCTAssertEqual(look(editor), .aqua)
        XCTAssertEqual(window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]), .darkAqua)
    }

    func testTheFieldKeepsItsAppearanceWhenTheWindowChanges() {
        let (window, editor) = field(in: .aqua)
        editor.appearance = .light
        window.appearance = NSAppearance(named: .darkAqua)
        XCTAssertEqual(look(editor), .aqua)
        editor.appearance = nil
        XCTAssertEqual(look(editor), .darkAqua)
    }

    #if HAS_IS_DARK
    /// Before the change: the removed property says the same as the appearance that was given.
    func testTheRemovedPropertyAgreesWithTheAppearance() {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let (_, editor) = field(in: name)
            for appearance in [PlatformAppearance.dark, .light] {
                editor.appearance = appearance
                XCTAssertEqual(editor.isDark, editor.appearance == .dark)
            }
        }
    }
    #endif
}
