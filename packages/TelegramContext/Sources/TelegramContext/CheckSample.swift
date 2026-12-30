#if DEBUG || SAMPLE_ACCOUNT
import Foundation
import SwiftSignalKit
import TelegramCore

public enum CheckSample {
    public static let mode = ProcessInfo.processInfo.environment["TG_CHECK_6"] ?? ""
    public static var isOn: Bool { !mode.isEmpty }
    public static var isPremium: Bool { mode != "free" }

    public static let me = user(7_770_001), anna = user(7_776_001), boris = user(7_776_002), clara = user(7_776_003), deleted = user(7_776_004), dora = user(7_776_005), bot = user(7_776_006), managed = user(7_776_007)
    public static let news = channel(7_776_110), direct = channel(7_776_111), forum = channel(7_776_120), manyMember = channel(7_776_130), manyAdmin = channel(7_776_131), joinedForum = channel(7_776_121), paid = channel(7_776_132), slow = channel(7_776_133)
    public static let basic = chat(7_776_140), cards = chat(7_776_141), imported = chat(7_776_142), samples = chat(7_776_143), mention = chat(7_776_144), music = chat(7_776_145), film = chat(7_776_146)
    public static let people: Int32 = 2, autoDelete: Int32 = 86_400
    public static let groupInvite = "CheckBuilders", channelInvite = "CheckNewsRoom"

    /// A dark cloud theme with the wallpaper that is in the program: its preview needs no server.
    public static var darkTheme: TelegramTheme? {
        guard isOn else { return nil }
        let settings = TelegramThemeSettings(baseTheme: .night, accentColor: 0x2ea6ff, outgoingAccentColor: nil, messageColors: [], animateMessageColors: false, wallpaper: .builtin(WallpaperSettings()))
        return TelegramTheme(id: 7_776_900, accessHash: 0, slug: "CheckNight", emoticon: nil, title: "Check Night", file: nil, settings: [settings], isCreator: false, isDefault: false, installCount: nil)
    }

    public static func folderCount(_ id: Int32) -> Int? { isOn ? id == people ? 12 : 128 : nil }

    private static func user(_ id: Int64) -> EnginePeer.Id { .init(namespace: Namespaces.Peer.CloudUser, id: ._internalFromInt64Value(id)) }
    private static func chat(_ id: Int64) -> EnginePeer.Id { .init(namespace: Namespaces.Peer.CloudGroup, id: ._internalFromInt64Value(id)) }
    private static func channel(_ id: Int64) -> EnginePeer.Id { .init(namespace: Namespaces.Peer.CloudChannel, id: ._internalFromInt64Value(id)) }

    static func members(_ peerId: EnginePeer.Id, _ category: ChannelMembersCategory, offset: Int32, engine: TelegramEngine) -> Signal<[RenderedChannelParticipant]?, NoError>? {
        guard isOn, let participants = participants(peerId) else { return nil }
        let shown: [ChannelParticipant]
        switch category {
        case .recent: shown = participants
        case .admins: shown = participants.filter { if case .creator = $0 { true } else { $0.adminInfo != nil } }
        default: shown = []
        }
        guard offset == 0, !shown.isEmpty else { return .single([]) }
        return engine.data.get(EngineDataMap(shown.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0.peerId) })) |> map { peers in
            shown.compactMap { participant in
                guard let peer = peers[participant.peerId] ?? nil else { return nil }
                return RenderedChannelParticipant(participant: participant, peer: peer)
            }
        }
    }

    public static func readStats(_ id: EngineMessage.Id, sent: Int32, engine: TelegramEngine) -> Signal<MessageReadStats?, NoError>? {
        guard isOn, [clara, cards].contains(id.peerId) else { return nil }
        let readers = id.peerId == clara ? [clara] : [anna, boris]
        return engine.data.get(EngineDataMap(readers.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) })) |> map { peers in
            var times: [EnginePeer.Id: Int32] = [:]
            for reader in readers { times[reader] = sent + 120 }
            return MessageReadStats(reactionCount: 1, peers: readers.compactMap { peers[$0] ?? nil }, readTimestamps: times)
        }
    }

    private static func participants(_ peerId: EnginePeer.Id) -> [ChannelParticipant]? {
        let joined = Int32(Date().timeIntervalSince1970) - 86_400
        func member(_ id: EnginePeer.Id, _ rights: TelegramChatAdminRightsFlags? = nil, by promoter: EnginePeer.Id = me, rank: String? = nil) -> ChannelParticipant {
            let info = rights.map { ChannelParticipantAdminInfo(rights: TelegramChatAdminRights(rights: $0), promotedBy: promoter, canBeEditedByAccountPeer: promoter == me) }
            return .member(id: id, invitedAt: joined, adminInfo: info, banInfo: nil, rank: rank, subscriptionUntilDate: nil)
        }
        switch peerId {
        case forum: return [.creator(id: me, adminInfo: nil, rank: nil), member(anna, rightsWithoutTags, rank: "Moderator"), member(boris), member(clara)]
        case manyMember: return [.creator(id: anna, adminInfo: nil, rank: nil), member(me), member(boris), member(clara)]
        case manyAdmin: return [.creator(id: anna, adminInfo: nil, rank: nil), member(me, .canBanUsers, by: anna), member(boris), member(clara)]
        default: return nil
        }
    }

    private static var rightsWithoutTags: TelegramChatAdminRightsFlags {
        [.canChangeInfo, .canDeleteMessages, .canBanUsers, .canInviteUsers, .canPinMessages, .canManageCalls, .canAddAdmins, .canPostStories, .canEditStories, .canDeleteStories, .canManageTopics, .canManageWelcomeMessages]
    }
}
#endif
