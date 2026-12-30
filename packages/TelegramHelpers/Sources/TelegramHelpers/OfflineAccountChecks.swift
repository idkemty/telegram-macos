#if DEBUG || SAMPLE_ACCOUNT
import Foundation
import SwiftSignalKit
import TelegramContext
@_spi(Testing) import TelegramCore

extension OfflineAccountSeed {
    private struct Shortcuts: Codable {
        let shortcuts: [QuickReplyMessageShortcut]
    }

    private struct Folders: Codable {
        let filters: [ChatListFilter]
        let displayTags: Bool
    }

    private static let spinningCircles = Data(base64Encoded:
        "H4sIAAAAAAAC/+1T7WrDMAx8F/1WjPyVrH6V0h9hS2lpWUNStoXgd5/keitZwpoHKMGWfOJOjg+N8AEBvPLKAMK+g2AJ4dhC4HDhUHL8hOC1QTjkeK6HpushbEe4DhAcE97fmDkj9td07FlWI5yYMsJFtjrhJ4aJIkKXMZ0wkb3xOKcdQsPRlpIl8pfAyl" +
        "o+Dz8pixzvtbL6rXEaIybFMkuKVBRGO7nK1vgSZZHU6mmNkG54P8X5/piX9IH+ULfN/WmgOcOsT+EIC+sX1CqDlcn3FfZe2K9/OmL6hD1/SvmtqSnmacoqU5aVjCfuTg8sIcVTQarSvG3cem/005uV3hT6xS2J8bvzejgxpNyGN/Pf3OziNyJ1+lQMBQAA")!

    static let checkEmoji = CheckSample.isOn ? Array(repeating: Item(id: 9_950, fixture: "check.tgs"), count: 4) : []

    static func storeCheckEmoji(_ engine: TelegramEngineUnauthorized) {
        guard let emoji = checkEmoji.first else { return }
        engine.resources.storeResourceData(id: EngineMediaResource.Id(resource(emoji).id), data: spinningCircles, synchronous: true)
        engine.resources.storeResourceData(id: EngineMediaResource.Id(resource(downloaded).id), data: Data(count: downloadedSize), synchronous: true)
    }

    private static let downloaded = Item(id: 9_981, fixture: "Archive.zip"), downloadedSize = 3_000_000

    /// Files of a chat are counted in Storage Usage only when the storage knows the message they came with.
    static func countCheckDownload(_ accounts: OpenAccounts) {
        _ = (accounts.states |> filter { $0.primary?.peerId == selfId } |> take(1)).start(next: { state in
            guard let box = state.primary?.postbox.mediaBox.storageBox else { return }
            let id = Data(resource(downloaded).id.stringRepresentation.utf8)
            box.add(reference: .init(peerId: CheckSample.samples.toInt64(), messageNamespace: UInt8(Namespaces.Message.Cloud), messageId: 1), to: id, contentType: MediaResourceUserContentType.file.rawValue)
            box.update(id: id, size: Int64(downloadedSize))
        })
    }

    private struct StoryListHead: Codable {
        let items: [Stories.StoredItem], pinnedIds: [Int32], totalCount: Int32, folders: [String]
    }

    static func storeCheckStories(_ transaction: EngineTestTransaction, timestamp: Int32) {
        for (index, owner) in [CheckSample.news, CheckSample.manyMember].enumerated() {
            let expiration = timestamp + 86_400
            let story = sampleStory(peerId: owner, id: 1, media: picture(items[0]), text: index == 0 ? "A story of a channel" : "A story of a group", timestamp: timestamp - 30 - Int32(index) * 10, expiration: expiration, isPublic: true)
            guard let entry = EngineCodableEntry(story), let state = EngineCodableEntry(Stories.PeerState(maxReadId: 0)) else { continue }
            transaction.setStoryItems(peerId: owner, items: [EngineStoredStoryEntry(value: entry, id: 1, expirationTimestamp: expiration, isCloseFriends: false, isLiveStream: false)])
            transaction.setPeerStoryState(peerId: owner, state: EngineStoredStoryPeerState(entry: state, maxSeenId: 0))
        }
        let own = (1 ... 3 as ClosedRange<Int32>).reversed().map { id in
            sampleStory(peerId: selfId, id: id, media: picture(items[Int(id) % 2]), text: id == 3 ? "My story" : "My pinned story \(id)", timestamp: timestamp - 200_000 + id * 60, expiration: timestamp - 100_000 + id * 60, isPinned: true, isPublic: true, isMy: true)
        }
        guard let head = EngineCodableEntry(StoryListHead(items: own, pinnedIds: [2, 1], totalCount: Int32(own.count), folders: [])) else { return }
        let key = EngineRawValueBoxKey(length: 9)
        key.setInt64(0, value: selfId.toInt64())
        key.setInt8(8, value: 0)
        transaction.putItemCacheEntry(id: EngineItemCacheEntryId(collectionId: Namespaces.CachedItemCollection.cachedPeerStoryListHeads, key: key), entry: head)
    }

    private static func storeCheckFolders(_ transaction: EngineTestTransaction) {
        func folder(_ id: Int32, _ title: ChatFolderTitle, _ kind: ChatListFilterPeerCategories, shared: Bool, without: [EnginePeer.Id], color: PeerNameColor) -> ChatListFilter {
            .filter(id: id, title: title, emoticon: nil, data: ChatListFilterData(isShared: shared, hasSharedLinks: false, categories: kind, excludeMuted: false, excludeRead: false, excludeArchived: true,
                                                                                  includePeers: ChatListFilterIncludePeers(), excludePeers: without, color: color))
        }
        let moving = MessageTextEntity(range: 7 ..< 9, type: .CustomEmoji(stickerPack: nil, fileId: 8_820_004))
        let folders = Folders(filters: [
            .allChats,
            folder(CheckSample.people, ChatFolderTitle(text: "People 🔥", entities: [moving], enableAnimations: true), [.contacts, .nonContacts], shared: false, without: [secondFriendId], color: .blue),
            folder(3, ChatFolderTitle(text: "Groups", entities: [], enableAnimations: false), .groups, shared: true, without: [], color: .red)
        ], displayTags: true)
        transaction.updatePreferencesEntry(key: PreferencesKeys.chatListFilters) { _ in EnginePreferencesEntry(folders) }
    }

    static func countCheckTraffic(_ accounts: OpenAccounts) {
        let megabyte: Int64 = 1024 * 1024
        let traffic: [(MediaResourceStatsCategory, Int64, Int64)] = [(.call, 15, 15), (.voiceMessages, 9, 2), (.stickers, 6, 0), (.image, 12, 3)]
        let account = accounts.states |> mapToSignal { state -> Signal<Account, NoError> in
            guard let account = state.primary, account.peerId == selfId else { return .complete() }
            return .single(account)
        }
        _ = (account |> take(1)).start(next: { account in
            for (category, incoming, outgoing) in traffic {
                let wifi = NetworkUsageStatsDirectionsEntry(incoming: incoming * megabyte, outgoing: outgoing * megabyte)
                updateAccountNetworkUsageStats(account: account, category: category, delta: NetworkUsageStatsConnectionsEntry(cellular: NetworkUsageStatsDirectionsEntry(incoming: 0, outgoing: 0), wifi: wifi))
            }
        })
    }

    static func populateCheckChats(transaction: EngineTestTransaction, timestamp: Int32) {
        typealias Check = CheckSample
        let anna = Check.anna, boris = Check.boris

        func store(_ peerId: EnginePeer.Id, _ number: Int32, from author: EnginePeer.Id, _ text: String = "", namespace: Int32 = Namespaces.Message.Cloud, date: Int32? = nil, thread: Int64? = nil,
                   tags: EngineMessage.Tags = [], globalTags: EngineMessage.GlobalTags = [], attributes: [EngineMessage.Attribute] = [], media: [EngineRawMedia] = [], forward: EngineLocalMessageForwardInfo? = nil) -> EngineTestStoreMessage {
            EngineTestStoreMessage(id: EngineMessage.Id(peerId: peerId, namespace: namespace, id: number), customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: thread,
                         timestamp: date ?? timestamp - 3600 + number * 60, flags: author == selfId ? [] : [.Incoming], tags: tags, globalTags: globalTags, localTags: [], forwardInfo: forward,
                         authorId: author, text: text, attributes: attributes, media: media)
        }
        func add(_ messages: [EngineTestStoreMessage], to peerId: EnginePeer.Id, threads: [Int64?] = [nil], pinned: Bool = false) {
            _ = transaction.addMessages(messages, location: .UpperHistoryBlock)
            for thread in threads {
                transaction.closeHistoryRange(peerId: peerId, threadId: thread, namespace: Namespaces.Message.Cloud, space: .everywhere, range: 1 ... Int32.max)
                if pinned { transaction.closeHistoryRange(peerId: peerId, threadId: thread, namespace: Namespaces.Message.Cloud, space: .tag(.pinned), range: 1 ... Int32.max) }
            }
            let last = Int32(messages.count)
            transaction.resetIncomingReadStates([peerId: [Namespaces.Message.Cloud: .idBased(maxIncomingReadId: last, maxOutgoingReadId: last, maxKnownId: last, count: 0, markedUnread: false)]])
        }
        func show(_ peerId: EnginePeer.Id, archived: Bool = false) {
            transaction.updatePeerChatListInclusion(peerId, inclusion: .ifHasMessagesOrOneOf(groupId: archived ? Namespaces.PeerGroup.archive : .root, pinningIndex: nil, minTimestamp: nil))
        }
        func channel(_ channelId: EnginePeer.Id, title: String, info: TelegramChannelInfo = .group(TelegramChannelGroupInfo(flags: [])), flags: TelegramChannelFlags = [], rights: TelegramChatAdminRightsFlags? = nil,
                     banned: TelegramChatBannedRightsFlags = [], linked: EnginePeer.Id? = nil, members: Int32 = 4, cached: CachedChannelFlags = [.canDisplayParticipants],
                     price: Int64? = nil, slowMode: Int32? = nil) {
            let stars = price.map { StarsAmount(value: $0, nanos: 0) }
            let channel = TelegramChannel(id: channelId, accessHash: .personal(channelId.toInt64()), title: title, username: nil, photo: [], creationDate: timestamp - 7200, version: 0,
                                          participationStatus: .member, info: info, flags: flags, restrictionInfo: nil, adminRights: rights.map { TelegramChatAdminRights(rights: $0) }, bannedRights: nil,
                                          defaultBannedRights: TelegramChatBannedRights(flags: banned, untilDate: .max), usernames: [], storiesHidden: nil, nameColor: nil,
                                          backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, emojiStatus: nil, approximateBoostLevel: nil,
                                          subscriptionUntilDate: nil, verificationIconFileId: nil, sendPaidMessageStars: stars, linkedMonoforumId: linked)
            transaction.updatePeersInternal([channel], update: { _, updated in updated })
            transaction.updatePeerCachedData(peerIds: [channelId]) { _, _ in
                CachedChannelData().withUpdatedFlags(cached).withUpdatedMembersHidden(.known(PeerMembersHidden(value: false)))
                    .withUpdatedParticipantsSummary(.init(memberCount: members, adminCount: 2, bannedCount: nil, kickedCount: nil))
                    .withUpdatedSendPaidMessageStars(stars).withUpdatedSlowModeTimeout(slowMode).withUpdatedSlowModeValidUntilTimestamp(slowMode.map { timestamp + $0 })
            }
            show(channelId)
        }
        func thread(_ peerId: EnginePeer.Id, _ threadId: Int64, title: String, color: Int32, author: EnginePeer.Id, last: Int32) {
            let data = MessageHistoryThreadData(creationDate: timestamp - 7200, isOwnedByMe: author == selfId, author: author, info: EngineMessageHistoryThread.Info(title: title, icon: nil, iconColor: color),
                                                incomingUnreadCount: 0, isMarkedUnread: false, maxIncomingReadId: last, maxKnownMessageId: last, maxOutgoingReadId: last, isClosed: false, isHidden: false,
                                                notificationSettings: .defaultSettings, isMessageFeeRemoved: false)
            guard let entry = EngineCodableEntry(data) else { return }
            transaction.setMessageHistoryThreadInfo(peerId: peerId, threadId: threadId, info: EngineStoredMessageHistoryThreadInfo(data: entry, summary: .init(totalUnreadCount: 0, isMarkedUnread: false, mutedUntil: nil, maxOutgoingReadId: last)))
        }
        func completeThreads(_ peerId: EnginePeer.Id) {
            transaction.setPeerThreadCombinedState(peerId: peerId, state: EngineTestStoredPeerThreadCombinedState(data: EngineCodableEntry(data: Data()), validIndexBoundary: .init(timestamp: 0, threadId: 0, messageId: 1)))
        }
        func link(_ text: String, _ url: String) -> [EngineMessage.Attribute] {
            [TextEntitiesMessageAttribute(entities: [MessageTextEntity(range: 0 ..< text.utf16.count, type: .TextUrl(url: url))])]
        }

        storeCheckFolders(transaction)
        storeReactions(transaction: transaction)
        transaction.updatePeersInternal([
            user(selfId, "Media", "Lab", flags: Check.isPremium ? [.isPremium] : []), user(anna, "Anna", "Check"), user(boris, "Boris", "Check"), user(Check.clara, "Clara", "Check"),
            user(Check.dora, "Dora", "Check"), user(Check.deleted, nil, nil), user(Check.bot, "Check", "Bot", botInfo: BotUserInfo(flags: [], inlinePlaceholder: nil))
        ], update: { _, updated in updated })
        transaction.updatePreferencesEntry(key: PreferencesKeys.appConfiguration) { entry in
            var config = entry?.get(AppConfiguration.self) ?? .defaultValue
            var values: [String: JSON] = [:]
            if case let .dictionary(stored)? = config.data { values = stored }
            values["autoarchive_setting_available"] = .bool(false)
            values["hidden_members_group_size_min"] = .number(100)
            values["premium_purchase_blocked"] = .bool(false)
            config.data = .dictionary(values)
            return EnginePreferencesEntry(config)
        }

        func groupCall(_ number: Int32, from author: EnginePeer.Id, duration: Int32?, missed: Bool = false, video: Bool = false) -> EngineTestStoreMessage {
            var flags: TelegramMediaActionType.ConferenceCall.Flags = []
            if missed { flags.insert(.isMissed) }
            if video { flags.insert(.isVideo) }
            let call = TelegramMediaActionType.ConferenceCall(callId: 7_700 + Int64(number), duration: duration, flags: flags, otherParticipants: [Check.clara, Check.dora])
            return store(boris, number, from: author, date: timestamp - 36_000 + number * 1800, globalTags: missed && author != selfId ? [.Calls, .MissedCalls] : .Calls, media: [TelegramMediaAction(action: .conferenceCall(call))])
        }
        show(boris)
        add([groupCall(1, from: boris, duration: 1500), groupCall(2, from: selfId, duration: 1500), groupCall(3, from: boris, duration: 2700, video: true),
             groupCall(4, from: boris, duration: nil, missed: true), groupCall(5, from: selfId, duration: nil, missed: true)], to: boris)

        func reaction(from peerId: EnginePeer.Id, listed: Bool) -> ReactionsMessageAttribute {
            ReactionsMessageAttribute(canViewList: listed, isTags: false, reactions: [MessageReaction(value: .builtin("👍"), count: 1, chosenOrder: nil)],
                                      recentPeers: [.init(value: .builtin("👍"), isLarge: false, isUnseen: false, isMy: false, peerId: peerId, timestamp: timestamp - 3000)], topPeers: [])
        }
        transaction.updatePeerCachedData(peerIds: [Check.clara]) { _, _ in CachedUserData().withUpdatedAbout("Reads and reacts") }
        show(Check.clara)
        add([store(Check.clara, 1, from: selfId, "Read, no reaction", tags: .pinned), store(Check.clara, 2, from: selfId, "Read, with a reaction", attributes: [reaction(from: Check.clara, listed: false)]),
             store(Check.clara, 3, from: selfId, "Read, with a reaction and its list", attributes: [reaction(from: Check.clara, listed: true)])], to: Check.clara, pinned: true)

        let channelRights: TelegramChatAdminRightsFlags = [.canChangeInfo, .canPostMessages, .canEditMessages, .canDeleteMessages, .canManageDirect]
        channel(Check.news, title: "Check Channel", info: .broadcast(TelegramChannelBroadcastInfo(flags: [])), rights: channelRights, linked: Check.direct, members: 1_250, cached: [.canViewStats])
        channel(Check.direct, title: "Check Channel Direct", flags: [.isMonoforum], rights: channelRights, linked: Check.news)
        add([store(Check.news, 1, from: Check.news, "Right click: View Statistics", attributes: [ViewCountMessageAttribute(count: 2048), ForwardCountMessageAttribute(count: 17)])], to: Check.news)
        func suggestion(_ stars: Int64, timestamp: Int32? = nil) -> SuggestedPostMessageAttribute {
            SuggestedPostMessageAttribute(amount: CurrencyAmount(amount: StarsAmount(value: stars, nanos: 0), currency: .stars), timestamp: timestamp, state: nil)
        }
        add([store(Check.direct, 1, from: anna, "Please post this for 100 Stars", thread: anna.toInt64(), attributes: [suggestion(100)]),
             store(Check.direct, 2, from: anna, "And this one tomorrow for 50 Stars", thread: anna.toInt64(), attributes: [suggestion(50, timestamp: timestamp + 86_400)])],
            to: Check.direct, threads: [nil, anna.toInt64()])
        thread(Check.direct, anna.toInt64(), title: "", color: 0, author: anna, last: 2)
        completeThreads(Check.direct)

        channel(Check.forum, title: "Check Forum", flags: [.isForum, .isCreator], members: 4)
        add([store(Check.forum, 1, from: selfId, "Recent Actions and Administrators are in the group info", thread: 1), store(Check.forum, 2, from: anna, "A question in a topic", thread: 2),
             store(Check.forum, 3, from: boris, "An answer in a topic", thread: 2)], to: Check.forum, threads: [nil, 1, 2])
        thread(Check.forum, 1, title: "General", color: 0x6FB9F0, author: selfId, last: 1)
        thread(Check.forum, 2, title: "Questions", color: 0xFFD67E, author: anna, last: 3)
        completeThreads(Check.forum)

        channel(Check.joinedForum, title: "Check Forum, member", flags: [.isForum], members: 4)
        add([store(Check.joinedForum, 1, from: anna, "Right click this group in the list: Leave Group", thread: 1)], to: Check.joinedForum, threads: [nil, 1])
        thread(Check.joinedForum, 1, title: "General", color: 0x6FB9F0, author: anna, last: 1)
        completeThreads(Check.joinedForum)

        channel(Check.manyMember, title: "Check 150, member", banned: [.banPinMessages], members: 150)
        add([store(Check.manyMember, 1, from: anna, "You are an ordinary member here", tags: .pinned)], to: Check.manyMember, pinned: true)
        channel(Check.manyAdmin, title: "Check 150, admin", rights: [.canBanUsers], banned: [.banAddMembers], members: 150)
        add([store(Check.manyAdmin, 1, from: anna, "You are an admin without the right to invite")], to: Check.manyAdmin)

        group(Check.basic, title: "Check Deleted Admin", about: "The second administrator deleted the account", created: timestamp - 7200, transaction: transaction, timestamp: timestamp)
        let participants: [GroupParticipant] = [.creator(id: selfId, rank: nil), .admin(id: Check.deleted, invitedBy: selfId, invitedAt: timestamp - 7200, rank: nil), .admin(id: anna, invitedBy: selfId, invitedAt: timestamp - 7200, rank: nil)]
        transaction.updatePeerCachedData(peerIds: [Check.basic]) { _, _ in CachedGroupData().withUpdatedParticipants(CachedGroupParticipants(participants: participants, version: 0)) }
        add([store(Check.basic, 1, from: anna, "Administrators are in the group info")], to: Check.basic)

        func option(_ number: UInt8, _ text: String, by author: EnginePeer.Id? = nil) -> TelegramMediaPollOption {
            TelegramMediaPollOption(text: text, entities: [], opaqueIdentifier: Data([number]), date: author == nil ? nil : timestamp - 30, addedBy: author)
        }
        func poll(_ id: Int64, _ text: String, _ options: [TelegramMediaPollOption], quiz: Bool = true, right: [UInt8] = [], chosen: [UInt8] = [], closed: Bool = false, open: Bool = false) -> TelegramMediaPoll {
            let voters = options.map { TelegramMediaPollOptionVoters(selected: chosen.contains($0.opaqueIdentifier[0]), opaqueIdentifier: $0.opaqueIdentifier, count: chosen.contains($0.opaqueIdentifier[0]) ? 2 : 1, isCorrect: right.contains($0.opaqueIdentifier[0])) }
            let results = TelegramMediaPollResults(voters: chosen.isEmpty && !closed ? nil : voters, totalVoters: 3, recentVoters: [], solution: nil, hasUnseenVotes: nil, canViewStats: false)
            return TelegramMediaPoll(pollId: EngineMedia.Id(namespace: Namespaces.Media.CloudPoll, id: id), publicity: .anonymous, kind: quiz ? .quiz(multipleAnswers: true) : .poll(multipleAnswers: false), text: text, textEntities: [],
                                     options: options, correctAnswers: nil, results: results, isClosed: closed, deadlineTimeout: nil, deadlineDate: nil, pollHash: 1, openAnswers: open, isCreator: closed)
        }
        let answers = [option(0, "Clean it"), option(1, "Label it"), option(2, "Leave it on the bench")]
        func webpage(_ id: Int64, url: String, type: String?, site: String, title: String, text: String, attributes: [TelegramMediaWebpageAttribute] = [], page: InstantPage? = nil) -> TelegramMediaWebpage {
            TelegramMediaWebpage(webpageId: EngineMedia.Id(namespace: Namespaces.Media.CloudWebpage, id: id), content: .Loaded(TelegramMediaWebpageLoadedContent(
                url: url, displayUrl: url.replacingOccurrences(of: "https://", with: ""), hash: 1, type: type, websiteName: site, title: title, text: text, embedUrl: nil, embedType: nil, embedSize: nil, duration: nil, author: nil,
                isMediaLargeByDefault: nil, imageIsVideoCover: false, image: nil, file: nil, story: nil, attributes: attributes, instantPage: page)))
        }

        let photo = picture(items[0], id: 9_931), second = picture(items[1], id: 9_932)
        func song(_ id: Int64, _ title: String, by performer: String?) -> TelegramMediaFile {
            file(items[5], id: id, mimeType: "audio/mp4", size: 4_096, attributes: [.Audio(isVoice: false, duration: 3, title: title, performer: performer, waveform: nil), .FileName(fileName: title + ".m4a")])
        }
        let track = song(9_941, "Track 01", by: nil), known = song(9_942, "Song", by: "Band")
        func caption(_ text: String) -> InstantPageCaption { InstantPageCaption(text: .plain(text), credit: .empty) }
        func image(_ image: TelegramMediaImage, _ text: String, url: String? = nil) -> InstantPageBlock { .image(id: image.imageId, caption: caption(text), url: url, webpageId: nil, spoiler: false) }
        let blocks: [InstantPageBlock] = [
            .title(.plain("Check article")), .paragraph(.plain("The first photo has a link, the second has none")), image(photo, "With a link", url: "https://example.com/offer"), image(second, "Without a link"),
            .slideshow(items: [image(photo, "First"), image(second, "Second", url: "https://example.com/offer")], caption: caption("The second slide has a link")), .audio(id: track.fileId, caption: caption("")), .audio(id: known.fileId, caption: caption(""))
        ]
        let media: [EngineMedia.Id: EngineMedia] = [photo.imageId: .image(photo), second.imageId: .image(second), track.fileId: .file(track), known.fileId: .file(known)]
        let article = InstantPage(blocks: blocks, media: media, isComplete: true, rtl: false, url: "https://example.com/article", views: nil)
        let buttons = [
            ReplyMarkupButton(title: "Open site", titleWhenForwarded: nil, action: .url("https://example.com"), style: nil),
            ReplyMarkupButton(title: "Log in", titleWhenForwarded: nil, action: .urlAuth(url: "https://example.com/login", buttonId: 1), style: nil),
            ReplyMarkupButton(title: "Press", titleWhenForwarded: nil, action: .callback(requiresPassword: false, data: EngineMemoryBuffer(data: Data("check".utf8))), style: nil)
        ]
        let stickers = [stickerFile(8_810_001, "😀", pack: .id(id: 8_800_001, accessHash: 1))]
        group(Check.cards, title: "Check Cards", about: "Polls, links and buttons", created: timestamp - 7200, transaction: transaction, timestamp: timestamp)
        let groupLink = "Join the group Builders", channelLink = "Join the channel News Room"
        let longAnswer = "In the lab on the second floor, next to the big window, after the morning meeting is over and everybody has had time to put the samples away and to clean the bench"
        let cards: [(EnginePeer.Id, String, [EngineMessage.Attribute], EngineRawMedia?)] = [
            (anna, "", [], poll(9_951, "Vote for the first two", answers)),
            (anna, "", [], poll(9_952, "Already answered, right click it", answers, right: [0, 1], chosen: [0, 2])),
            (anna, "", [], poll(9_953, "Where do we meet?", [option(0, longAnswer), option(1, "In the park")], quiz: false, open: true)),
            (selfId, "", [], poll(9_954, "Closed, right click my option", [option(0, "In the lab"), option(1, "On the roof", by: selfId)], quiz: false, right: [], chosen: [1], closed: true, open: true)),
            (anna, groupLink, link(groupLink, "https://t.me/+" + Check.groupInvite), nil),
            (anna, channelLink, link(channelLink, "https://t.me/+" + Check.channelInvite), nil),
            (anna, "https://t.me/addstickers/labstickers", [], webpage(9_961, url: "https://t.me/addstickers/labstickers", type: "telegram_stickerset", site: "Telegram", title: "Lab Stickers", text: "Add this sticker set", attributes: [.stickerPack(.init(flags: [], files: stickers))])),
            (anna, "https://t.me/addemoji/labemoji", [], webpage(9_962, url: "https://t.me/addemoji/labemoji", type: "telegram_stickerset", site: "Telegram", title: "Lab Emoji", text: "Add this emoji set", attributes: [.stickerPack(.init(flags: [.isEmoji], files: stickers))])),
            (anna, "https://t.me/newbot/check", [], webpage(9_963, url: "https://t.me/newbot/check", type: "telegram_newbot", site: "Telegram", title: "New bot", text: "Create a bot")),
            (anna, "https://example.com/article", [], webpage(9_964, url: "https://example.com/article", type: "article", site: "Example", title: "Check article", text: "Photos with links and two songs", page: article)),
            (Check.bot, "Three buttons of a bot", [ReplyMarkupMessageAttribute(rows: buttons.map { ReplyMarkupRow(buttons: [$0]) }, flags: [.inline], placeholder: nil)], nil),
            (selfId, "", [], TelegramMediaTodo(flags: [.othersCanAppend, .othersCanComplete], text: "Before we leave", textEntities: [], items: [.init(text: "Clean the bench", entities: [], id: 1), .init(text: "Label the samples", entities: [], id: 2), .init(text: "Turn off the rig", entities: [], id: 3)],
                                               completions: [.init(id: 1, date: timestamp - 600, completedBy: anna)])),
            (selfId, "Read by the group, with a reaction", [reaction(from: anna, listed: true)], nil),
            (selfId, "https://example.com/bench", [], webpage(9_965, url: "https://example.com/bench", type: "article", site: "Example", title: "My link", text: "Edit this message, then use the paper clip"))
        ]
        add(cards.enumerated().map { index, card in store(Check.cards, Int32(index + 1), from: card.0, card.1, attributes: card.2, media: card.3.map { [$0] } ?? []) }, to: Check.cards)

        transaction.setPreferencesEntry(key: PreferencesKeys.shortcutMessages(), value: EnginePreferencesEntry(Shortcuts(shortcuts: [QuickReplyMessageShortcut(id: 21, shortcut: "address"), QuickReplyMessageShortcut(id: 22, shortcut: "thanks")])))
        let replies = [(21, "We are at 1 Sample Street"), (22, "Thank you for writing")] as [(Int32, String)]
        _ = transaction.addMessages(replies.map { store(selfId, $0.0, from: selfId, $0.1, namespace: Namespaces.Message.QuickReplyCloud, thread: Int64($0.0)) }, location: .Random)

        show(Check.dora, archived: true)
        func from(_ name: String?, _ user: EnginePeer.Id? = nil, sent: Int32) -> EngineLocalMessageForwardInfo {
            EngineLocalMessageForwardInfo(authorId: user, sourceId: nil, sourceMessageId: nil, date: sent, authorSignature: name, psaType: nil, flags: [.isImported])
        }
        // Older than the chats above, so that the chat list keeps its first rows.
        let old = timestamp - 80_000
        func moved(_ number: Int32, to peerId: EnginePeer.Id, by author: EnginePeer.Id = anna, _ text: String = "", _ forward: EngineLocalMessageForwardInfo?, attributes: [EngineMessage.Attribute] = [], media: [EngineRawMedia] = []) -> EngineTestStoreMessage {
            store(peerId, number, from: author, text, date: old + number, tags: media.isEmpty ? [] : media[0] is TelegramMediaImage ? [.photoOrVideo, .photo] : .file, attributes: attributes, media: media, forward: forward)
        }
        group(Check.imported, title: "Check Imported", about: "Messages from another app, added by Anna", created: old - 7200, transaction: transaction, timestamp: timestamp)
        let longAgo = timestamp - 40 * 86_400, yesterday = timestamp - 86_400
        let paper = file(items[4], id: 9_971, mimeType: "application/pdf", size: 4_096, attributes: [.FileName(fileName: "Plan.pdf")])
        add([
            moved(1, to: Check.imported, "Hello from the other app", from("Ada Lovelace", sent: longAgo)),
            moved(2, to: Check.imported, "Two messages of Ada in a row", from("Ada Lovelace", sent: longAgo + 60)),
            moved(3, to: Check.imported, "Boris is found by his number", from(nil, boris, sent: longAgo + 120)),
            moved(4, to: Check.imported, "", from("Alan Turing", sent: yesterday), media: [picture(items[0], id: 9_972)]),
            moved(5, to: Check.imported, "A photo with a caption", from("Alan Turing", sent: yesterday + 60), media: [picture(items[1], id: 9_973)]),
            moved(6, to: Check.imported, "", from("Ada Lovelace", sent: yesterday + 120), media: [paper]),
            moved(7, to: Check.imported, "Written when it was imported", from("Ada Lovelace", sent: old + 7)),
            moved(8, to: Check.imported, "Anna's own message, not imported", nil),
            moved(9, to: Check.imported, by: selfId, "My reply to Ada", nil, attributes: [ReplyMessageAttribute(messageId: EngineMessage.Id(peerId: Check.imported, namespace: Namespaces.Message.Cloud, id: 1), threadMessageId: nil, quote: nil, isQuote: false, innerSubject: nil)])
        ], to: Check.imported)
        let voice = file(voiceItem, mimeType: "audio/ogg", size: 4_096, attributes: [.Audio(isVoice: true, duration: 7, title: nil, performer: nil, waveform: nil)])
        add([moved(1, to: Check.dora, by: Check.dora, "An imported message in a private chat", from("Dora Check", sent: longAgo)), moved(2, to: Check.dora, by: Check.dora, "This chat is in the archive", nil),
             store(Check.dora, 3, from: selfId, date: old + 3, tags: .voiceOrInstantVideo, media: [voice])], to: Check.dora)

        func film(_ id: Int64, width: Int32, height: Int32, codec: String?, name: String, others: [TelegramMediaFile] = []) -> TelegramMediaFile {
            TelegramMediaFile(fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: id), partialReference: nil, resource: resource(items[2]), previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: "video/mp4", size: 311_487,
                              attributes: [.Video(duration: 3, size: PixelDimensions(width: width, height: height), flags: [.supportsStreaming], preloadSize: nil, coverTime: nil, videoCodec: codec), .FileName(fileName: name)], alternativeRepresentations: others)
        }
        let sizes = [(9_982, 1440, 816), (9_983, 720, 408)] as [(Int64, Int32, Int32)]
        let qualities = sizes.flatMap { id, width, height in
            [film(id, width: width, height: height, codec: "h264", name: "film.mp4"), file(items[2], id: id + 10, mimeType: "application/x-mpegurl", size: 512, attributes: [.FileName(fileName: "mtproto:\(id)")])]
        }
        func groupCard(_ id: Int64, _ url: String, type: String, title: String) -> TelegramMediaWebpage { webpage(id, url: url, type: type, site: "Telegram", title: title, text: "You are invited to this group") }
        let samples: [(String, EngineRawMedia, EngineMessage.Tags)] = [
            ("A downloaded file", file(downloaded, mimeType: "application/zip", size: downloadedSize, attributes: [.FileName(fileName: downloaded.fixture)]), .file),
            ("", TelegramMediaMap(latitude: 50.087654321098765, longitude: 14.421098765432109, heading: nil, accuracyRadius: nil, venue: nil), []),
            ("https://t.me/+CheckRequest", groupCard(9_984, "https://t.me/+CheckRequest", type: "telegram_megagroup_request", title: "Asks before joining"), .webPage),
            ("https://t.me/+CheckOpen", groupCard(9_985, "https://t.me/+CheckOpen", type: "telegram_megagroup", title: "Open to everybody"), .webPage),
            ("A film in two qualities", film(9_986, width: 1440, height: 816, codec: nil, name: "film.mp4", others: qualities), [.photoOrVideo, .video])
        ]
        group(Check.samples, title: "Check Samples", about: "A file, a place, two invitations and a film", created: old - 7200, transaction: transaction, timestamp: timestamp)
        add(samples.enumerated().map { index, sample in store(Check.samples, Int32(index + 1), from: anna, sample.0, date: old - 600 + Int32(index), tags: sample.2, media: [sample.1]) }, to: Check.samples)
        group(Check.film, title: "Check Film", about: "A film in one quality", created: old - 7200, transaction: transaction, timestamp: timestamp)
        add([store(Check.film, 1, from: anna, "A short film", date: old - 900, tags: [.photoOrVideo, .video], media: [film(9_989, width: 640, height: 360, codec: nil, name: "clip.mp4")])], to: Check.film)

        group(Check.music, title: "Check Music", about: "Two songs, the second has no tags", created: old - 7200, transaction: transaction, timestamp: timestamp)
        let untagged = file(items[5], id: 9_988, mimeType: "audio/mp4", size: 4_096, attributes: [.Audio(isVoice: false, duration: 3, title: nil, performer: nil, waveform: nil), .FileName(fileName: "Interview.m4a")])
        add([song(9_987, "Song", by: "Band"), untagged].enumerated().map { index, song in store(Check.music, Int32(index + 1), from: anna, date: old - 1000 + Int32(index), tags: .music, media: [song]) }, to: Check.music)

        channel(Check.paid, title: "Check Paid Messages", price: 25)
        add([store(Check.paid, 1, from: anna, "A message here costs 25 Stars", date: old - 1200)], to: Check.paid)
        channel(Check.slow, title: "Check Slow Mode", info: .group(TelegramChannelGroupInfo(flags: [.slowModeEnabled])), slowMode: 3600)
        add([store(Check.slow, 1, from: anna, "One message an hour", date: old - 1300), store(Check.slow, 2, from: selfId, "My message of this hour", date: old - 1290)], to: Check.slow)

        transaction.updatePeersInternal([user(Check.managed, "Elena", "With a Bot")], update: { _, updated in updated })
        transaction.updatePeerCachedData(peerIds: [Check.managed]) { _, _ in
            CachedUserData().withUpdatedPeerStatusSettings(PeerStatusSettings(flags: [], managingBot: .init(id: Check.bot, manageUrl: "https://example.com/manage", isPaused: false, canReply: true)))
        }
        show(Check.managed)
        add([store(Check.managed, 1, from: Check.managed, "A bot answers in this chat", date: old - 1800)], to: Check.managed)

        group(Check.mention, title: "Check Mention", about: "One unread message for you", created: old - 7200, transaction: transaction, timestamp: timestamp)
        let call = "Media, look at this", name = [TextEntitiesMessageAttribute(entities: [MessageTextEntity(range: 0 ..< 5, type: .TextMention(peerId: selfId))]), ConsumablePersonalMentionMessageAttribute(consumed: false, pending: false)] as [EngineMessage.Attribute]
        // The counter first: a message stored after it in the same transaction is the one it counts.
        transaction.resetMessageCounter(.init(peerId: Check.mention, threadId: nil, kind: .mention), holeUpperBound: 0, count: 1, confirmed: true, answerMessageIds: [2])
        add([store(Check.mention, 1, from: anna, "Read before", date: old - 2400), store(Check.mention, 2, from: anna, call, date: old - 2390, attributes: name)], to: Check.mention)
        transaction.resetIncomingReadStates([Check.mention: [Namespaces.Message.Cloud: .idBased(maxIncomingReadId: 1, maxOutgoingReadId: 2, maxKnownId: 2, count: 1, markedUnread: false)]])

        let sticker = file(items[6], id: 9_920, mimeType: "application/x-tgsticker", size: 4_096, attributes: [.Sticker(displayText: "😀", packReference: nil, maskData: nil), .FileName(fileName: "sticker.tgs")])
        let scheduled = [timestamp + 86_400, 0x7ffffffe].enumerated().map { index, date in
            store(friendId, Int32(index + 1), from: selfId, namespace: Namespaces.Message.ScheduledCloud, date: date, attributes: [InlineBotMessageAttribute(peerId: nil, title: "Weather")], media: [sticker])
        }
        _ = transaction.addMessages(scheduled, location: .Random)
    }
}
#endif
