import SwiftUI

/// What the answer is doing, step by step, while it works: the steps already done in secondary text, the current one
/// with a pulsing symbol. It stays while the text streams in below it.
struct AnswerStatus: View {
    let message: ChatItem
    let stopping: Bool

    var body: some View {
        VStack(alignment: .leading) {
            ForEach(message.steps.enumerated(), id: \.offset) { i, step in
                AnswerStepRow(step: step, active: i == message.steps.count - 1, stopping: stopping,
                              sourceCount: message.sourceCount, laterCount: laterCount(after: i))
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    /// Deep Research: how many sub-questions the split produced (known from the next step).
    private func laterCount(after i: Int) -> Int? {
        message.steps.dropFirst(i + 1).first { $0.kind == .subQuestion }?.count
    }
}
