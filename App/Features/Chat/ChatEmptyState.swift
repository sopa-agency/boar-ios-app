import BoarAnswer
import SwiftUI

/// The home screen: a few topic rows resting just above the question field (the keyboard opens with it), each listing
/// validated questions to ask. The answer style lives in the composer's style button.
struct ChatEmptyState: View {
    let suggestions: [String]
    let noModel: Bool
    let chat: ChatController
    let onAsk: (String) -> Void
    let onFill: (String) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        // Sits on the composer when it fits; scrolls when it doesn't (a notice on top, large text sizes).
        ScrollView {
            content
        }
        .defaultScrollAnchor(noModel ? .center : .bottom, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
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
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(HomeTopic.topics(for: suggestions)) { topic in
                        TopicRow(topic: topic, onAsk: onAsk, onFill: onFill)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private func openModels() {
        model.selection = .screen(.models)
    }
}
