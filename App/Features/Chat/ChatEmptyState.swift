import SwiftUI

/// components/ChatEmptyState.tsx: a standard empty state, then the suggested questions (tap asks; the context menu puts
/// the question in the composer to edit).
struct ChatEmptyState: View {
    let suggestions: [String]
    let noModel: Bool
    let onAsk: (String) -> Void
    let onFill: (String) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack {
                if noModel {
                    ContentUnavailableView {
                        Label("No Answer Model", systemImage: "cpu")
                    } description: {
                        Text("Download an answer model to start asking questions.")
                    } actions: {
                        Button("Open Models", action: openModels)
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    ContentUnavailableView {
                        Label("Ask BOAR", systemImage: "text.bubble")
                    } description: {
                        Text("Answers from this iPhone, with sources")
                    } actions: {
                        ForEach(suggestions, id: \.self) { key in
                            if let s = SuggestionText.questions[key] {
                                SuggestionButton(topic: s.topic, question: s.question, onAsk: onAsk, onFill: onFill)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func openModels() {
        model.selection = .screen(.models)
    }
}
