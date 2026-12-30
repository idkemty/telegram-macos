#if DEBUG || SAMPLE_ACCOUNT
import TelegramCore

extension AdminLogFact {
    package static func checkSample(actor: EnginePeer, member: EnginePeer, date: Int32) -> [AdminLogFact] {
        func rights(_ flags: TelegramChatAdminRightsFlags) -> RenderedChannelParticipant {
            let info = ChannelParticipantAdminInfo(rights: TelegramChatAdminRights(rights: flags), promotedBy: actor.id, canBeEditedByAccountPeer: true)
            return RenderedChannelParticipant(participant: .member(id: member.id, invitedAt: date, adminInfo: info, banInfo: nil, rank: nil, subscriptionUntilDate: nil), peer: member)
        }
        let actions: [AdminLogEventAction] = [
            .changeAvailableReactions(previousValue: .all, updatedValue: .limited([.builtin("👍"), .builtin("🔥"), .custom(8_820_001), .custom(8_820_002), .stars])),
            .participantToggleAdmin(prev: rights(.canBanUsers), new: rights([.canBanUsers, .canManageRanks])),
            .changeTitle(prev: "Forum", new: "Check Forum")
        ]
        let peers = [actor.id: actor._asPeer(), member.id: member._asPeer()]
        return actions.enumerated().map { index, action in
            AdminLogFact(AdminLogItem(id: Int64(actions.count - index), date: date - Int32(index) * 7200, peerId: actor.id, action: action, peers: peers), media: { _ in nil }, reactionId: String.init(describing:))
        }
    }
}
#endif
