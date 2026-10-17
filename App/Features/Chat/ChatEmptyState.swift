import BoarAnswer
import SwiftUI

/// The home screen (components/ChatEmptyState.tsx): the question prompt, suggested questions as cards (tap asks; the
/// context menu puts the question in the composer to edit), and the answer style in plain sight above the composer.
struct ChatEmptyState: View {
    let suggestions: [String]
    let noModel: Bool
    @Bindable var chat: ChatController
    let onAsk: (String) -> Void
    let onFill: (String) -> Void
    let onTones: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        // Centred when it fits; scrolls when it doesn't (a notice on top, large text sizes).
        ScrollView {
            content
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 24) {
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
                VStack(alignment: .leading, spacing: 8) {
                    Text("What do you want to know?")
                        .font(.largeTitle.bold())
                    Text("Answers come from your library on this iPhone, with sources. No internet needed.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Try asking")
                        .font(.footnote.bold())
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                    // An odd count leads with one full-width card, so the grid never leaves a card alone in its row.
                    if let first = cards.first, !cards.count.isMultiple(of: 2) {
                        SuggestionCard(topic: first.topic, question: first.question, onAsk: onAsk, onFill: onFill, minHeight: nil)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)],
                              spacing: 10) {
                        ForEach(cards.dropFirst(cards.count % 2), id: \.question) { s in
                            SuggestionCard(topic: s.topic, question: s.question, onAsk: onAsk, onFill: onFill)
                        }
                    }
                }
                styleBar
            }
        }
        .padding()
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    /// The answer style and Deep Research, one tap away (the composer's style button does the same).
    private var styleBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Answer style")
                .font(.footnote.bold())
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button(action: onTones) {
                    Label(chat.currentTone.label, systemImage: chat.currentTone.symbol)
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Choose how BOAR answers")
                Toggle(isOn: $chat.deepResearchEnabled) {
                    Label("Deep Research", systemImage: Symbols.deepResearch)
                        .lineLimit(1)
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
            }
            .buttonBorderShape(.capsule)
            .font(.subheadline)
        }
    }

    private var cards: [(topic: String, question: String)] {
        Array(suggestions.compactMap { SuggestionText.questions[$0] }.prefix(4))
    }

    private func openModels() {
        model.selection = .screen(.models)
    }
}
