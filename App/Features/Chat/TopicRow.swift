import SwiftUI

/// One topic on the home screen, a plain row above the question field. A tap lists its questions: picking one asks it,
/// or puts it in the question field to edit first.
struct TopicRow: View {
    let topic: HomeTopic
    let onAsk: (String) -> Void
    let onFill: (String) -> Void
    /// The icon column, so the names line up at every text size.
    @ScaledMetric(relativeTo: .body) private var iconWidth = 26

    var body: some View {
        Menu {
            Section {
                ForEach(topic.questions, id: \.self) { question in
                    Button(question) { onAsk(question) }
                }
            }
            if let first = topic.questions.first {
                Button("Edit Before Asking", systemImage: "pencil") { onFill(first) }
            }
        } label: {
            HStack(spacing: 16) {
                Image(systemName: topic.symbol)
                    .foregroundStyle(topic.color)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                Text(topic.name)
                    .foregroundStyle(.primary)
            }
            .font(.body)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Shows questions to ask"))
    }
}
