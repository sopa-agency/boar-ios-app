import SwiftUI

/// components/ChatEmptyState.tsx: a standard empty state, then the suggested questions (tap asks; the context menu puts
/// the question in the composer to edit).
struct ChatEmptyState: View {
    let suggestions: [String]
    let noModel: Bool
    let chat: ChatController
    let onAsk: (String) -> Void
    let onFill: (String) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        // Centred when it fits; scrolls at large text sizes.
        ViewThatFits(in: .vertical) {
            content
                .frame(maxHeight: .infinity)
            ScrollView {
                content
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var content: some View {
        VStack {
            LoadCrashNotice(chat: chat)
            if noModel {
                ContentUnavailableView {
                    Label("No Answer Model", systemImage: Symbols.model)
                } description: {
                    Text("Download an answer model to start asking questions.")
                } actions: {
                    Button("Open Models", action: openModels)
                        .buttonStyle(.borderedProminent)
                }
            } else {
                ContentUnavailableView {
                    Label("Ask BOAR", systemImage: "bubble.left.and.text.bubble.right")
                } description: {
                    Text("Answers come from your library, right on this iPhone.")
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack {
                    ForEach(suggestions, id: \.self) { key in
                        if let s = SuggestionText.questions[key] {
                            SuggestionButton(topic: s.topic, question: s.question, onAsk: onAsk, onFill: onFill)
                        }
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private func openModels() {
        model.selection = .screen(.models)
    }
}
