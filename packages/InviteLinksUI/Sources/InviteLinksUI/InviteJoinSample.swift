#if DEBUG || SAMPLE_ACCOUNT
import InputDataUI
import LoomCore
import LoomUI
import TelegramContext

extension InviteJoinScreens {
    public static func presentSample(_ hash: String, context: any AccountContextProtocol) -> Bool {
        guard CheckSample.isOn, [CheckSample.groupInvite, CheckSample.channelInvite].contains(hash) else { return false }
        let isChannel = hash == CheckSample.channelInvite
        let state: [String: Value] = ["name": .string(isChannel ? "News Room" : "Builders"), "participants": .int(42), "channel": .bool(true), "broadcast": .bool(isChannel), "hash": .string(hash)]
        return LoomScreens.present("invite.requestJoin", context: context, state: state) != nil
    }
}
#endif
