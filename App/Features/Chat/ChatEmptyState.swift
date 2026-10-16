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
                Spacer(minLength: 24)
                VStack(alignment: .leading, spacing: 8) {
                    Text("What do you want to know?")
                        .font(.title.bold())
                    Text("Answers come from your library, right on this iPhone, with sources.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                Spacer(minLength: 24)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Try asking")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(rows.enumerated(), id: \.element.question) { index, s in
                            if index > 0 {
                                Divider().padding(.leading, 58)
                            }
                            SuggestionRow(topic: s.topic, question: s.question, onAsk: onAsk, onFill: onFill)
                        }
                    }
                    .background(.background.secondary, in: .rect(cornerRadius: 16))
                }
            }
        }
        .padding()
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private var rows: [(topic: String, question: String)] {
        suggestions.compactMap { SuggestionText.questions[$0] }
    }

    private func openModels() {
        model.selection = .screen(.models)
    }
}
