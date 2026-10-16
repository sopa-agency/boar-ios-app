import BoarAnswer
import SwiftUI

/// The answer's body: the stage while it starts, the reasoning in progress or on demand, then the markdown text.
struct AnswerContent: View {
    let message: ChatItem
    let chat: ChatController
    let split: SplitThinking
    let shown: String
    let streaming: Bool
    let showReasoning: Bool

    var body: some View {
        if message.text.isEmpty && streaming {
            Label {
                Text(chat.stopping ? String(localized: "Stopping…") : chat.activity?.label ?? "")
            } icon: {
                ProgressView()
            }
            .foregroundStyle(.secondary)
        } else if split.thinkingInProgress && split.answer.isEmpty {
            Text(streaming ? String((split.thinking ?? "").suffix(160)) : String(localized: "Reasoning didn't finish before the reply ended (stopped or out of tokens)."))
                .font(.footnote)
                .italic()
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if let thinking = split.thinking, showReasoning {
                    Text(thinking)
                        .font(.footnote)
                        .italic()
                        .foregroundStyle(.secondary)
                }
                MarkdownText(text: shown, sourceCount: streaming ? 0 : message.sources.count)
            }
        }
    }
}
