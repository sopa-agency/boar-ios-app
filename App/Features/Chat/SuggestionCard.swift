import SwiftUI

/// A suggested question as a card: the topic's colored icon and name, then the question. Tap asks it; the context menu
/// offers editing it first.
struct SuggestionCard: View {
    let topic: String
    let question: String
    let onAsk: (String) -> Void
    let onFill: (String) -> Void
    /// Grid cards share one height; a full-width card fits its text.
    var minHeight: CGFloat? = 112

    var body: some View {
        let style = SuggestionTopicStyle(topic: topic)
        Button(action: ask) {
            VStack(alignment: .leading, spacing: 10) {
                Label {
                    Text(topic)
                        .font(.footnote.bold())
                        .foregroundStyle(style.color)
                } icon: {
                    Image(systemName: style.symbol)
                        .font(.footnote.bold())
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(style.color.gradient, in: .rect(cornerRadius: 7))
                }
                .accessibilityHidden(true)
                Text(question)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .background(.background.secondary, in: .rect(cornerRadius: 18))
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(question))
        .accessibilityHint(Text("Asks BOAR. \(topic)."))
        .contextMenu {
            Button("Ask", systemImage: Symbols.send, action: ask)
            Button("Edit Before Asking", systemImage: "pencil", action: fill)
        }
    }

    private func ask() {
        onAsk(question)
    }

    private func fill() {
        onFill(question)
    }
}
