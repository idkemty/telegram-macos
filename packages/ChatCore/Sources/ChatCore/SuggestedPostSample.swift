#if DEBUG || SAMPLE_ACCOUNT
import Foundation
import SwiftSignalKit
import TelegramContext
@_spi(Testing) import TelegramCore

enum SuggestedPostSample {
    static let balance = StarsAmount(value: 1_000, nanos: 0)
    private static let chats: Set<Int64> = [7_770_302, 7_770_304]

    static func covers(_ context: any AccountContextProtocol, _ id: EngineMessage.Id) -> Bool {
        ProcessInfo.processInfo.environment["TG_OFFLINE_SEED_SUGGESTED"] == "1" && context.peerId.id._internalGetInt64Value() == 7_770_001
            && chats.contains(id.peerId.id._internalGetInt64Value())
    }

    static func answer(_ context: any AccountContextProtocol, _ id: EngineMessage.Id, accepted: Bool, timestamp: Int32?) -> Signal<Never, NoError> {
        context.engine.messages.debugApplySampleUpdates { transaction in
            transaction.updateMessage(id) { message in
                let attributes = message.attributes.map { attribute -> EngineMessage.Attribute in
                    guard let post = attribute as? SuggestedPostMessageAttribute else { return attribute }
                    return SuggestedPostMessageAttribute(amount: post.amount, timestamp: timestamp ?? post.timestamp, state: accepted ? .accepted : .rejected)
                }
                return .update(EngineTestStoreMessage(id: message.id, customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: message.threadId, timestamp: message.timestamp,
                                                      flags: EngineTestStoreMessageFlags(message.flags), tags: message.tags, globalTags: [], localTags: [], forwardInfo: nil,
                                                      authorId: message.author?.id, text: message.text, attributes: attributes, media: message.media))
            }
        } |> ignoreValues |> delay(1, queue: .mainQueue())
    }
}
#endif
