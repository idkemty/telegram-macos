import ChatHistoryModel
import ChatModeTypes
import Foundation
import LoomSignalBridge
import SwiftSignalKit
import TelegramContext
import TelegramCore
import Colors
import XCTest
@testable import AIAssistantUI
@testable import ChatUI
@testable import LocalAgent

extension ChatHistoryMediaModeTests {
    func testFloatingSendMessageAndFilePresentConfirmedDrafts() throws {
        try assertFloatingDraft(tool: "send_message", params: ["chat": "134", "text": "Meet at noon"], caption: "Meet at noon")
        try assertFloatingDraft(tool: "send_message", params: ["chat": "134", "text": "Meet at noon"], caption: "Meet at noon", edits: true)

        installImageDecodeFixture()
        for edits in [false, true] {
            try assertFloatingDraft(tool: "send_file", params: ["chat": "134", "name": "photo.png", "data": "iVBORw0KGgoAAAANSUhEUgAAAAIAAAADCAYAAAC56t6BAAAAEklEQVR4nGP4z8DAwMDAAAQYAAkAAf8BBQ0DAAAAAElFTkSuQmCC", "caption": "At the station", "_tainted": true, "_said": "Send the photo"], caption: "At the station", edits: edits)
        }
    }

    private func assertFloatingDraft(tool: String, params: [String: Any], caption: String, edits: Bool = false) throws {
        applyMacEnglishStrings()
        let shared = try sharedCardAccount()
        let context = MediaModeTestContext(account: shared.account, accountManager: shared.accountManager)
        let recipient = user(EnginePeer.Id(134), name: "Recipient")
        run(context.account.postbox) { $0.updatePeersInternal([recipient], update: { _, p in p }) }

        let frame = NSRect(x: 0, y: 0, width: 420, height: 480)
        context.playbackWindow = UITestBootstrap.window(size: frame.size)
        let overlay = TestWindow.focused(frame); defer { overlay.orderOut(nil) }
        AIAssistantEncryptedStorage.configure(rootDirectory: URL(fileURLWithPath: context.account.basePath), key: Data(repeating: 7, count: 32), legacyPreferences: nil)
        let storageLocked = AIAssistantEncryptedStorage.isLocked; AIAssistantEncryptedStorage.setLocked(false); defer { AIAssistantEncryptedStorage.setLocked(storageLocked) }
        let locked = LocalAgentPasscodeGate.shared.isLocked; LocalAgentPasscodeGate.shared.setLocked(false); defer { LocalAgentPasscodeGate.shared.setLocked(locked) }
        let chats = AIAssistantChats.shared(context: context), contents = chats.current
        contents.floatingWindow = overlay; chats.floating = ({ $0 === contents }, { _ in }, { _ in }, {}, { nil }, { true }); defer { chats.floating = nil }
        var messages: [EngineRawMessage] = []
        let view = contents.historyView.start(next: { h, _ in messages = h.entries.map(\.message) }); defer { view.dispose() }
        var offered: LocalAgentConfirmation?
        AppActions.register(.localAgentConfirm) { _, input in
            offered = input.0
            if !chats.confirm(input.0, completion: input.1) { XCTFail(); input.1(.declined) }
        }
        defer { AppActions.unregister(.localAgentConfirm) }

        let dispatcher = LocalAgentActionDispatcher(environment: TelegramAgentEnvironment(context: context), permissions: { LocalAgentPermissions() }).authorizedDispatcher(chatKey: contents.chatKey)
        let handed = expectation(description: "handed")
        DispatchQueue.global().async {
            XCTAssertEqual((try? dispatcher.perform(action: tool, params: params).get() as? [String: Any])?["awaiting_user"] as? Bool, true)
            handed.fulfill()
        }
        wait(for: [handed], timeout: 10)
        let message = try XCTUnwrap(messages.last { $0.text == caption })
        guard case let .card(card)? = message.attributes.compactMap({ $0 as? ChatAssistantWidgetAttribute }).first?.content else { return XCTFail() }
        let buttons = tool == "send_file" ? ["Cancel", "Send", "Edit Before Sending"] : ["Cancel", "Send", "Open in Chat", "Always allow sending to Recipient"]
        XCTAssertTrue(card.title.contains("Recipient") && card.buttons.map(\.title) == buttons && card.buttons.map(\.request) == (tool == "send_file" ? ["confirm:no", "confirm:yes", "confirm:edit"] : ["confirm:no", "confirm:yes", "confirm:edit", "confirm:always"]))

        let entry = ChatHistoryEntry.MessageEntry(message, message.index, true, .bubble, .Full(rank: nil, rankType: .none, header: .normal), nil, .init())
        let row = try XCTUnwrap(prepareRows([entry], interaction: ChatInteraction(chatLocation: .peer(message.id.peerId), context: context, mode: .customChatContents(contents: contents))).first as? ChatCompactAssistantWidgetItem)
        XCTAssertEqual(row.caption?.attributedString.string, caption)
        if tool == "send_file" {
            XCTAssertEqual((message.media.first as? TelegramMediaImage)?.representations.first?.dimensions, PixelDimensions(2, 3))
            let preview = try XCTUnwrap(ChatLoomDrawnCard.assistantWidget(row, width: 420, height: row.height, env: .detached)?.groups.flatMap(\.layers).compactMap { if case let .imageSource(_, f) = $0 { return f }; return nil }.first)
            let firstButton = try XCTUnwrap(row.buttons.first)
            XCTAssertTrue(preview.width > 0 && abs(preview.width / preview.height - 2.0 / 3.0) < 0.01 && preview.maxY <= firstButton.frame.minY)
        }
        XCTAssertEqual(row.buttons.map { $0.title.attributedString.string }, buttons)
        var opening: ChatOpening?
        AppActions.register(.chatOpen) { opening = $1 }
        defer { AppActions.unregister(.chatOpen) }
        try XCTUnwrap(row.buttons.first { $0.title.attributedString.string == buttons[edits ? 2 : 0] }).invoke()
        XCTAssertEqual(contents.historyRecords.last?.draft?.state, edits ? .opened : .declined)
        XCTAssertEqual(opening?.location.peerId, edits ? recipient.id : nil)
        switch opening?.action {
        case let .inputText(text, _): XCTAssertTrue(tool == "send_message" && text.inputText == caption)
        case let .files(list, text, _): XCTAssertTrue(tool == "send_file" && list.count == 1 && list[0].hasSuffix("photo.png") && text?.inputText == caption)
        default: XCTAssertFalse(edits)
        }

        overlay.orderOut(nil)
        var hidden = try XCTUnwrap(offered)
        let before = contents.historyRecords.count
        var outcome: LocalAgentPendingConfirmation.Outcome?
        XCTAssertTrue(hidden.handsOff && chats.confirm(hidden, completion: { outcome = $0 }) && outcome == .declined && contents.historyRecords.count == before)
        hidden.handsOff = false
        XCTAssertFalse(chats.confirm(hidden, completion: { _ in XCTFail() }))
    }
}
