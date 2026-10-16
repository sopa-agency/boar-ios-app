import SwiftUI

/// A suggested question: tap asks it; the context menu offers editing it first.
struct SuggestionButton: View {
    let topic: String
    let question: String
    let onAsk: (String) -> Void
    let onFill: (String) -> Void

    var body: some View {
        Button(action: ask) {
            Text(question)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .accessibilityHint(Text("Asks BOAR. \(topic)."))
        .contextMenu {
            Button("Ask", systemImage: "paperplane", action: ask)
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
