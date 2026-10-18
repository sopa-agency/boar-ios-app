import BoarAnswer
import SwiftUI

/// The home screen: a few topic rows resting just above the question field (the keyboard opens with it). A tap on a topic
/// shows its questions in their place, each answered by the built-in library. The answer style lives in the composer's
/// style button.
struct ChatEmptyState: View {
    let noModel: Bool
    let chat: ChatController
    let onAsk: (String) -> Void
    @Environment(AppModel.self) private var model
    /// The topic whose questions are showing; nil shows the topics.
    @State private var openTopic: String?

    var body: some View {
        // Sits on the composer when it fits; scrolls when it doesn't (a notice on top, large text sizes).
        ScrollView {
            content
        }
        .defaultScrollAnchor(noModel ? .center : .bottom, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .onAppear { BuiltinLibraryRefresh.run(services: chat.services) }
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
                let topics = HomeTopic.all
                if let topic = topics.first(where: { $0.id == openTopic }) {
                    TopicQuestions(topic: topic, onAsk: onAsk, onBack: { show(nil) })
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(topics) { topic in
                            TopicRow(topic: topic, onOpen: { show(topic.id) })
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .leading)))
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private func show(_ topic: String?) {
        withAnimation(.snappy) { openTopic = topic }
    }

    private func openModels() {
        model.selection = .screen(.models)
    }
}
