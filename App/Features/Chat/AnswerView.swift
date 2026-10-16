import BoarAnswer
import SwiftUI

/// The answer (ChatScreen.tsx assistantBubble): its stage line while it starts, the streamed text, the reasoning, the
/// numbered sources, and the footer (rating, receipt, copy, share).
struct AnswerView: View {
    let message: ChatItem
    let chat: ChatController
    let onOpenSource: (ChatSource) -> Void
    @State private var showReasoning = false

    private var streaming: Bool { chat.answeringId == message.id }
    private var split: SplitThinking { AnswerText.splitThinking(message.text) }
    /// Sources are attached when the reply finishes, so invented citations are cleaned only then.
    private var shown: String {
        streaming ? split.answer : AnswerText.splitInlineBullets(AnswerText.cleanCitations(split.answer, sourceCount: message.sources.count))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            AnswerContent(message: message, chat: chat, split: split, shown: shown, streaming: streaming, showReasoning: showReasoning)
            if !message.sources.isEmpty {
                SourcesList(sources: message.sources, onOpen: onOpenSource)
            }
            if message.stopped { MessageNote(symbol: "stop.circle", text: "Stopped by user") }
            if message.timedOut { MessageNote(symbol: "timer", text: "A research step took too long and was cut short") }
            if !message.text.isEmpty && !streaming {
                AnswerFooter(message: message, chat: chat, shown: shown, hasReasoning: split.thinking != nil, showReasoning: $showReasoning)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A citation "[n]" in this answer opens this answer's source n.
        .environment(\.openURL, OpenURLAction(handler: openCitation))
    }

    private func openCitation(_ url: URL) -> OpenURLAction.Result {
        guard url.scheme == "boar-source" else { return .systemAction }
        if let n = Int(url.host() ?? ""), n >= 1, n <= message.sources.count { onOpenSource(message.sources[n - 1]) }
        return .handled
    }
}
