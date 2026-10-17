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
    /// Where the rotation of the validated questions starts: a new chat shows a different set, and "More Questions"
    /// moves on to the next ones.
    @State private var start = Int.random(in: 0..<64)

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
                    HStack {
                        Text("Try asking")
                            .font(.footnote.bold())
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if all.count > cards.count {
                            Button("More Questions", systemImage: "arrow.trianglehead.2.clockwise", action: rotate)
                                .font(.footnote.bold())
                                .buttonStyle(.borderless)
                        }
                    }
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

    private var all: [(topic: String, question: String)] {
        suggestions.compactMap { SuggestionText.questions[$0] }
    }

    /// Up to four questions, taken in turn from the validated ones.
    private var cards: [(topic: String, question: String)] {
        let all = all
        guard all.count > 4 else { return all }
        return (0..<4).map { all[(start + $0) % all.count] }
    }

    private func rotate() {
        withAnimation(.snappy) { start += 4 }
    }

    private func openModels() {
        model.selection = .screen(.models)
    }
}
