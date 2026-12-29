#if DEBUG || SAMPLE_ACCOUNT
import Foundation
import Postbox
import TelegramCore

extension OfflineAccountSeed {
    static func populateCheckChats(transaction: Transaction, timestamp: Int32) {
        func id(_ namespace: PeerId.Namespace, _ value: Int64) -> PeerId { PeerId(namespace: namespace, id: PeerId.Id._internalFromInt64Value(value)) }
        func store(_ peerId: PeerId, _ number: Int32, from author: PeerId, _ text: String, thread: Int64? = nil, tags: MessageTags = [], attributes: [MessageAttribute] = []) -> StoreMessage {
            StoreMessage(id: MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: number), customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: thread, timestamp: timestamp - 3600 + number * 60, flags: [.Incoming],
                         tags: tags, globalTags: [], localTags: [], forwardInfo: nil, authorId: author, text: text, attributes: attributes, media: [])
        }
        func add(_ messages: [StoreMessage], to peerId: PeerId, threads: [Int64?] = [nil], spaces: [MessageHistoryHoleOperationSpace] = [.everywhere]) {
            _ = transaction.addMessages(messages, location: .UpperHistoryBlock)
            for thread in threads {
                for space in spaces { transaction.closeHistoryRange(peerId: peerId, threadId: thread, namespace: Namespaces.Message.Cloud, space: space, range: 1 ... Int32.max) }
            }
        }
        func channel(_ channelId: PeerId, title: String, info: TelegramChannelInfo, flags: TelegramChannelFlags, linked: PeerId) {
            let rights = TelegramChatAdminRights(rights: [.canPostMessages, .canDeleteMessages, .canManageDirect])
            let channel = TelegramChannel(id: channelId, accessHash: .personal(channelId.toInt64()), title: title, username: nil, photo: [], creationDate: timestamp - 7200, version: 0,
                                          participationStatus: .member, info: info, flags: flags, restrictionInfo: nil, adminRights: rights, bannedRights: nil, defaultBannedRights: nil, usernames: [], storiesHidden: nil, nameColor: nil,
                                          backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, emojiStatus: nil, approximateBoostLevel: nil,
                                          subscriptionUntilDate: nil, verificationIconFileId: nil, sendPaidMessageStars: nil, linkedMonoforumId: linked)
            transaction.updatePeersInternal([channel], update: { _, updated in updated })
            transaction.updatePeerCachedData(peerIds: [channelId]) { _, _ in CachedChannelData() }
            transaction.updatePeerChatListInclusion(channelId, inclusion: .ifHasMessagesOrOneOf(groupId: .root, pinningIndex: nil, minTimestamp: nil))
        }

        let anna = id(Namespaces.Peer.CloudUser, 7_770_401), boris = id(Namespaces.Peer.CloudUser, 7_770_402), bot = id(Namespaces.Peer.CloudUser, 7_770_403)
        transaction.updatePeersInternal([user(anna, "Anna", "Check"), user(boris, "Boris", "Check"), user(bot, "Check", "Bot", botInfo: BotUserInfo(flags: [], inlinePlaceholder: nil))], update: { _, updated in updated })

        let news = id(Namespaces.Peer.CloudChannel, 7_770_410), direct = id(Namespaces.Peer.CloudChannel, 7_770_411)
        channel(news, title: "Check Channel", info: .broadcast(TelegramChannelBroadcastInfo(flags: [])), flags: [], linked: direct)
        channel(direct, title: "Check Channel Direct", info: .group(TelegramChannelGroupInfo(flags: [])), flags: [.isMonoforum], linked: news)
        add([store(news, 1, from: news, "Write to the channel")], to: news)
        let long = String(repeating: "a long line that keeps the newest messages off the screen, ", count: 5)
        add((1 ... 45 as ClosedRange<Int32>).map { number in
            let author = number > 40 ? anna : boris
            return store(direct, number, from: author, number > 40 ? "Question \(number - 40) from Anna" : "Message \(number) from Boris, \(long)", thread: author.toInt64())
        }, to: direct, threads: [nil, anna.toInt64(), boris.toInt64()])
        transaction.resetIncomingReadStates([direct: [Namespaces.Message.Cloud: .idBased(maxIncomingReadId: 5, maxOutgoingReadId: 45, maxKnownId: 45, count: 40, markedUnread: false)]])
        for (person, read, last, unread) in [(anna, 0, 45, 5), (boris, 5, 40, 35)] as [(PeerId, Int32, Int32, Int32)] {
            let data = MessageHistoryThreadData(creationDate: timestamp - 7200, isOwnedByMe: false, author: person, info: EngineMessageHistoryThread.Info(title: "", icon: nil, iconColor: 0), incomingUnreadCount: unread, isMarkedUnread: false,
                                                maxIncomingReadId: read, maxKnownMessageId: last, maxOutgoingReadId: last, isClosed: false, isHidden: false, notificationSettings: .defaultSettings, isMessageFeeRemoved: false)
            guard let entry = CodableEntry(data) else { continue }
            transaction.setMessageHistoryThreadInfo(peerId: direct, threadId: person.toInt64(), info: StoredMessageHistoryThreadInfo(data: entry, summary: .init(totalUnreadCount: unread, isMarkedUnread: false, mutedUntil: nil, maxOutgoingReadId: last)))
        }
        transaction.setPeerThreadCombinedState(peerId: direct, state: StoredPeerThreadCombinedState(data: CodableEntry(data: Data()), validIndexBoundary: .init(timestamp: 0, threadId: 0, messageId: 1)))

        let pins = id(Namespaces.Peer.CloudGroup, 7_770_420)
        let button = ReplyMarkupButton(title: "Press me", titleWhenForwarded: nil, action: .callback(requiresPassword: false, data: MemoryBuffer(data: Data("check".utf8))), style: nil)
        group(pins, title: "Check Pins", about: "A pinned message with a button", created: timestamp - 7200, transaction: transaction, timestamp: timestamp)
        add([store(pins, 1, from: bot, "Pinned with a button", tags: [.pinned], attributes: [ReplyMarkupMessageAttribute(rows: [ReplyMarkupRow(buttons: [button])], flags: [.inline], placeholder: nil)]),
             store(pins, 2, from: bot, "Pinned without a button", tags: [.pinned]), store(pins, 3, from: friendId, "Open the list of pinned messages")], to: pins, spaces: [.everywhere, .tag(.pinned)])
    }
}
#endif
