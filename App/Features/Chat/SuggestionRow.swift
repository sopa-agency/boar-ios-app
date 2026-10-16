import SwiftUI

/// A suggested question as a Settings-style row: colored icon, the question, a chevron. Tap asks it; the context menu
/// offers editing it first.
struct SuggestionRow: View {
    let topic: String
    let question: String
    let onAsk: (String) -> Void
    let onFill: (String) -> Void

    var body: some View {
        let style = SuggestionTopicStyle(topic: topic)
        Button(action: ask) {
            HStack(spacing: 12) {
                Image(systemName: style.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(style.color.gradient, in: .rect(cornerRadius: 7))
                    .accessibilityHidden(true)
                Text(question)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
