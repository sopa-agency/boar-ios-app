import BoarAnswer
import SwiftUI
import UIKit

/// A message bubble (ChatScreen.tsx bubble / userBubble / assistantBubble): the user's question on the right; the
/// answer on the left with its stage line while it starts, the streamed text, the reasoning, the numbered sources,
/// and the footer (rating, receipt, copy, share).
struct MessageRow: View {
    let message: ChatItem
    let chat: ChatController
    let onReuse: (String) -> Void
    let onOpenSource: (ChatSource) -> Void
    @Environment(\.boarTheme) private var theme

    var body: some View {
        if message.isUser {
            HStack {
                Spacer(minLength: 48)
                Text(message.text)
                    .font(BrandFont.bodyLarge)
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(theme.userBubble, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 8, topTrailingRadius: 20))
                    .contextMenu {
                        Button("Ask Again", systemImage: "arrow.uturn.down") { onReuse(message.text) }
                        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.text }
                    }
                    .accessibilityLabel(Text("You: \(message.text)"))
            }
        } else {
            AnswerBubble(message: message, chat: chat, onOpenSource: onOpenSource)
        }
    }
}

private struct AnswerBubble: View {
    let message: ChatItem
    let chat: ChatController
    let onOpenSource: (ChatSource) -> Void
    @Environment(\.boarTheme) private var theme
    @State private var showReasoning = false

    private var streaming: Bool { chat.answeringId == message.id }
    private var split: SplitThinking { AnswerText.splitThinking(message.text) }
    /// Sources are attached when the reply finishes, so invented citations are cleaned only then.
    private var shown: String {
        streaming ? split.answer : AnswerText.splitInlineBullets(AnswerText.cleanCitations(split.answer, sourceCount: message.sources.count))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image("Brand/mascot")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .clipShape(.rect(cornerRadius: 4))
                    .accessibilityHidden(true)
                Text(verbatim: "BOAR")
                    .font(BrandFont.captionSemibold)
                    .foregroundStyle(theme.accent)
            }
            content
            if !message.sources.isEmpty {
                SourcesList(sources: message.sources, onOpen: onOpenSource)
            }
            if message.stopped { Badge(symbol: "stop.circle", text: "Stopped by user") }
            if message.timedOut { Badge(symbol: "timer", text: "A research step took too long and was cut short") }
            if !message.text.isEmpty && !streaming {
                Divider().padding(.top, 4)
                footer
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface.opacity(0.92), in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 8, bottomTrailingRadius: 20, topTrailingRadius: 20))
        .overlay(UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 8, bottomTrailingRadius: 20, topTrailingRadius: 20).strokeBorder(theme.border, lineWidth: 1))
        // A citation "[n]" in this answer opens this answer's source n.
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == "boar-source" else { return .systemAction }
            if let n = Int(url.host() ?? ""), n >= 1, n <= message.sources.count { onOpenSource(message.sources[n - 1]) }
            return .handled
        })
    }

    @ViewBuilder private var content: some View {
        let split = split
        if message.text.isEmpty && streaming {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(chat.stopping ? String(localized: "Stopping…") : chat.activity?.label ?? "")
                    .font(BrandFont.body)
                    .foregroundStyle(theme.textSecondary)
            }
            .accessibilityElement(children: .combine)
        } else if split.thinkingInProgress && split.answer.isEmpty {
            Text(streaming ? String((split.thinking ?? "").suffix(160)) : String(localized: "Reasoning didn't finish before the reply ended (stopped or out of tokens)."))
                .font(BrandFont.caption.italic())
                .foregroundStyle(theme.textSecondary)
                .padding(.leading, 8)
                .overlay(alignment: .leading) { Rectangle().fill(theme.border).frame(width: 2) }
        } else {
            if let thinking = split.thinking, showReasoning {
                Text(thinking)
                    .font(BrandFont.caption.italic())
                    .foregroundStyle(theme.textSecondary)
                    .padding(.leading, 8)
                    .overlay(alignment: .leading) { Rectangle().fill(theme.border).frame(width: 2) }
            }
            MarkdownText(text: shown, sourceCount: streaming ? 0 : message.sources.count)
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Button {
                chat.rate(message.id, "up")
            } label: {
                Image(systemName: message.feedback == "up" ? "hand.thumbsup.fill" : "hand.thumbsup")
            }
            .accessibilityLabel(message.feedback == "up" ? "Rated helpful" : "Helpful")
            Button {
                chat.rate(message.id, "down")
            } label: {
                Image(systemName: message.feedback == "down" ? "hand.thumbsdown.fill" : "hand.thumbsdown")
            }
            .accessibilityLabel(message.feedback == "down" ? "Rated unhelpful" : "Unhelpful")
            Spacer(minLength: 4)
            if let receipt = message.receipt {
                ReceiptButton(receipt: receipt)
            }
            if split.thinking != nil {
                Button {
                    showReasoning.toggle()
                } label: {
                    Image(systemName: showReasoning ? "brain.fill" : "brain")
                }
                .accessibilityLabel(showReasoning ? "Hide reasoning" : "Show reasoning")
            }
            Button {
                UIPasteboard.general.string = shown
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .accessibilityLabel("Copy answer")
            ShareLink(item: shown) {
                Image(systemName: "square.and.arrow.up")
            }
            .accessibilityLabel("Share answer")
        }
        .buttonStyle(.borderless)
        .font(.subheadline)
        .foregroundStyle(theme.textSecondary)
    }
}

/// The numbered sources under an answer (components/SourceFootnotes.tsx); each opens the passage the model read.
private struct SourcesList: View {
    let sources: [ChatSource]
    let onOpen: (ChatSource) -> Void
    @Environment(\.boarTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Retrieved sources", systemImage: "books.vertical")
                .font(BrandFont.captionSemibold)
                .foregroundStyle(theme.accentSecondary)
                .padding(.top, 4)
            ForEach(sources) { source in
                Button {
                    onOpen(source)
                } label: {
                    HStack(spacing: 8) {
                        Text(verbatim: "\(source.number)")
                            .font(BrandFont.monoSmall.weight(.bold))
                            .foregroundStyle(theme.accentSecondary)
                            .frame(minWidth: 20, minHeight: 20)
                            .background(theme.accentSecondary.opacity(0.15), in: .circle)
                        Text(source.title)
                            .font(BrandFont.captionMedium)
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let sim = source.similarity {
                            Text(sim, format: .percent.precision(.fractionLength(0)))
                                .font(BrandFont.monoSmall)
                                .foregroundStyle(theme.accent)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(theme.card, in: .rect(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Source \(source.number): \(source.title)"))
                .accessibilityHint(Text("Shows the passage BOAR read"))
            }
        }
    }
}

private struct Badge: View {
    let symbol: String
    let text: LocalizedStringKey
    @Environment(\.boarTheme) private var theme

    var body: some View {
        Label(text, systemImage: symbol)
            .font(BrandFont.captionMedium)
            .foregroundStyle(theme.warning)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(theme.warning.opacity(0.12), in: .rect(cornerRadius: 6))
    }
}
