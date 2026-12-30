import InputDataUI
import LoomUI
import TelegramContext
import TelegramCore
import SwiftSignalKit
import ChatHistoryModel

extension ChatController {
    func installPollsActions() {
        let context = self.context
        let chatInteraction = self.chatInteraction
        chatInteraction.revealFactCheck = { [weak self] messageId in
            self?.mutateState { current in
                current.factCheck.formSymmetricDifference([messageId])
            }
        }

        chatInteraction.togglePollSolution = { [weak self] messageId in
            self?.mutateState { current in
                current.solutionRevealed.formSymmetricDifference([messageId])
            }
        }

        chatInteraction.vote = { [weak self] messageId, opaqueIdentifiers, submit in
            guard let `self` = self else {return}
            
            self.mutateState { state in
                state.solutionRevealed.remove(messageId)
                state.pollAnswers[messageId] = ChatPollStateData(identifiers: opaqueIdentifiers, isLoading: submit && !opaqueIdentifiers.isEmpty)
            }
            
            if submit {
                #if DEBUG || SAMPLE_ACCOUNT
                if CheckSample.isOn, !opaqueIdentifiers.isEmpty, messageId.peerId == CheckSample.cards {
                    let message = context.engine.data.get(TelegramEngine.EngineData.Item.Messages.Message(id: messageId)) |> deliverOnMainQueue
                    self.run(.poll(messageId), message.start(next: { [weak self] message in
                        self?.mutateState { $0.pollAnswers.removeValue(forKey: messageId) }
                        guard let self, let poll = message?._asMessage().anyMedia as? TelegramMediaPoll else { return }
                        let voters = poll.options.enumerated().map { index, option in
                            TelegramMediaPollOptionVoters(selected: opaqueIdentifiers.contains(option.opaqueIdentifier), opaqueIdentifier: option.opaqueIdentifier, count: 1, isCorrect: index < 2)
                        }
                        let results = TelegramMediaPollResults(voters: voters, totalVoters: 3, recentVoters: [], solution: .init(text: "Clean and label both", entities: []), hasUnseenVotes: nil, canViewStats: false)
                        let answered = TelegramMediaPoll(pollId: poll.pollId, publicity: poll.publicity, kind: poll.kind, text: poll.text, textEntities: [], options: poll.options, correctAnswers: nil, results: results, isClosed: false, deadlineTimeout: nil, deadlineDate: nil, pollHash: 1)
                        ChatPollVoteFeedback.give(answered, for: messageId, interaction: self.chatInteraction)
                    }))
                    return
                }
                #endif
                let request = context.engine.messages.requestMessageSelectPollOption(messageId: messageId, opaqueIdentifiers: opaqueIdentifiers) |> deliverOnMainQueue
                guard let signal = opaqueIdentifiers.isEmpty ? self.chatInteraction.messageWait(request, on: messageId) : request else { return }
                
                self.run(.poll(messageId), signal.start(next: { [weak self] poll in
                    self?.mutateState { $0.pollAnswers.removeValue(forKey: messageId) }
                    delay(0.1) { [weak self] in
                        if let self, let poll { ChatPollVoteFeedback.give(poll, for: messageId, interaction: self.chatInteraction) }
                    }
                }, error: { [weak self] error in
                    switch error {
                    case .generic, .restrictedToSubscribers:
                        let message = context.engine.data.get(TelegramEngine.EngineData.Item.Messages.Message(id: messageId))
                        _ = (message |> deliverOnMainQueue).start(next: { result in
                            if let message = result?._asMessage(), let poll = message.anyMedia as? TelegramMediaPoll,
                               let text = pollVoteRestrictionText(poll: poll, chatPeer: message.peers[message.id.peerId]) {
                                LoomAppUI.toast(text, for: context.window)
                            } else {
                                LoomAppUI.info(L.unscoped.unknownError, for: context.window)
                            }
                        })
                    }
                    self?.mutateState { $0.pollAnswers.removeValue(forKey: messageId) }
                }))
            }
        }

        chatInteraction.closePoll = { [weak self] messageId in
            guard let `self` = self else {return}
            self.run(.poll(messageId), context.engine.messages.requestClosePoll(messageId: messageId).start())
        }

        chatInteraction.addPollOption = { messageId, pollOption, answered in
            context.sayIfRefused(context.engine.messages.addPollOption(messageId: messageId, text: pollOption.text, entities: pollOption.entities, mediaReference: pollOption.media.flatMap( { AnyMediaReference.standalone(media:$0) })), answered: answered)
        }

        chatInteraction.deletePollOption = { [weak self] messageId, opaqueIdentifier in
            guard let `self` = self else { return }
            self.run(.poll(messageId), context.sayIfRefused(context.engine.messages.deletePollOption(messageId: messageId, opaqueIdentifier: opaqueIdentifier)))
        }
    }
}
