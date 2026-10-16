import SwiftUI

/// components/ChatEmptyState.tsx: the boar, the name and tagline, then the suggested questions (tap asks; the context
/// menu puts the question in the composer to edit).
struct ChatEmptyState: View {
    let suggestions: [String]
    let noModel: Bool
    let onAsk: (String) -> Void
    let onFill: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.boarTheme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    Image("Brand/mascot")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)
                    Text(verbatim: "BOAR")
                        .font(BrandFont.headline)
                        .foregroundStyle(theme.textPrimary)
                    Text("Answers from this iPhone, with sources")
                        .font(BrandFont.captionMedium)
                        .foregroundStyle(theme.accent)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                if noModel {
                    ContentUnavailableView {
                        Label("No Answer Model", systemImage: "cpu")
                    } description: {
                        Text("Download an answer model to start asking questions.")
                    } actions: {
                        Button("Open Models") { model.selection = .screen(.models) }
                            .buttonStyle(.borderedProminent)
                    }
                } else if !suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Try asking")
                            .font(BrandFont.captionMedium)
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 4)
                        ForEach(suggestions, id: \.self) { key in
                            if let s = SuggestionText.questions[key] {
                                SuggestionCard(topic: s.topic, question: s.question, onAsk: onAsk, onFill: onFill)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct SuggestionCard: View {
    let topic: String
    let question: String
    let onAsk: (String) -> Void
    let onFill: (String) -> Void
    @Environment(\.boarTheme) private var theme

    var body: some View {
        Button {
            onAsk(question)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(topic)
                    .font(BrandFont.captionSemibold)
                    .foregroundStyle(theme.accent)
                Text(question)
                    .font(BrandFont.body)
                    .foregroundStyle(theme.textPrimary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(theme.card, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(question))
        .accessibilityHint(Text("Asks BOAR. \(topic)."))
        .contextMenu {
            Button("Ask", systemImage: "paperplane") { onAsk(question) }
            Button("Edit Before Asking", systemImage: "pencil") { onFill(question) }
        }
    }
}
