#if DEBUG || SAMPLE_ACCOUNT
import TelegramCore

extension AdminLogFact {
    package static func checkSample(actor: EnginePeer, member: EnginePeer, date: Int32, flags: AdminLogEventsFlags) -> [AdminLogFact] {
        func rights(_ flags: TelegramChatAdminRightsFlags) -> RenderedChannelParticipant {
            let info = ChannelParticipantAdminInfo(rights: TelegramChatAdminRights(rights: flags), promotedBy: actor.id, canBeEditedByAccountPeer: true)
            return RenderedChannelParticipant(participant: .member(id: member.id, invitedAt: date, adminInfo: info, banInfo: nil, rank: nil, subscriptionUntilDate: nil), peer: member)
        }
        func person(_ banned: TelegramChatBannedRightsFlags = []) -> RenderedChannelParticipant {
            let ban = banned.isEmpty ? nil : ChannelParticipantBannedInfo(rights: TelegramChatBannedRights(flags: banned, untilDate: .max), restrictedBy: actor.id, timestamp: date, isMember: !banned.contains(.banReadMessages))
            return RenderedChannelParticipant(participant: .member(id: member.id, invitedAt: date, adminInfo: nil, banInfo: ban, rank: nil, subscriptionUntilDate: nil), peer: member)
        }
        let events: [(AdminLogEventsFlags, AdminLogEventAction)] = [
            (.unkick, .participantToggleBan(prev: person(.banReadMessages), new: person())),
            (.kick, .participantToggleBan(prev: person(), new: person(.banReadMessages))),
            (.unban, .participantToggleBan(prev: person(.banSendText), new: person())),
            (.ban, .participantToggleBan(prev: person(), new: person(.banSendText))),
            (.invite, .participantInvite(person())),
            (.join, .participantJoin),
            (.settings, .changeAvailableReactions(previousValue: .all, updatedValue: .limited([.builtin("👍"), .builtin("🔥"), .custom(8_820_001), .custom(8_820_002), .stars]))),
            (.promote, .participantToggleAdmin(prev: rights(.canBanUsers), new: rights([.canBanUsers, .canManageRanks]))),
            (.info, .changeTitle(prev: "Forum", new: "Check Forum"))
        ]
        let peers = [actor.id: actor._asPeer(), member.id: member._asPeer()]
        return events.enumerated().filter { flags.contains($1.0) }.map { index, event in
            AdminLogFact(AdminLogItem(id: Int64(events.count - index), date: date - Int32(index) * 7200, peerId: actor.id, action: event.1, peers: peers), media: { _ in nil }, reactionId: String.init(describing:))
        }
    }
}
#endif
