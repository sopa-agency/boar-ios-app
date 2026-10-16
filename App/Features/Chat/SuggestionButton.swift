import SwiftUI

/// A suggested question: tap asks it; the context menu offers editing it first.
struct SuggestionButton: View {
    let topic: String
    let question: String
    let onAsk: (String) -> Void
    let onFill: (String) -> Void

    var body: some View {
        Button(action: ask) {
            Label(question, systemImage: "text.magnifyingglass")
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle)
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
