import SwiftUI

/// One step of an answer in progress: "Searching your library…" while it runs, "Found 3 sources" once done.
struct AnswerStepRow: View {
    let step: AnswerStep
    let active: Bool
    let stopping: Bool
    let sourceCount: Int?
    /// Deep Research: the number of sub-questions, for the finished split step.
    let laterCount: Int?

    var body: some View {
        VStack(alignment: .leading) {
            Label {
                title
            } icon: {
                Image(systemName: symbol)
                    .symbolEffect(.pulse, isActive: active && !stopping)
            }
            .foregroundStyle(active ? .primary : .secondary)
            if active, step.kind == .subQuestion, let i = step.index, let n = step.count, n > 0 {
                ProgressView(value: Double(i), total: Double(n))
                    .accessibilityHidden(true)
            }
        }
    }

    /// A finished search that found sources shows the sources symbol; everything else keeps the step's own.
    private var symbol: String {
        if step.kind == .searching, !active, let n = sourceCount, n > 0 { return Symbols.sources }
        return step.symbol
    }

    private var title: Text {
        if active && stopping { return Text("Stopping…") }
        switch step.kind {
        case .loading:
            return active ? Text("Loading the model…") : Text("Loaded the model")
        case .searching:
            if active { return Text("Searching your library…") }
            guard let n = sourceCount else { return Text("Searched your library") }
            return n == 0 ? Text("No matching sources") : Text("Found ^[\(n) source](inflect: true)")
        case .thinking:
            return active ? Text("Thinking…") : Text("Thought it over")
        case .splitting:
            if active { return Text("Splitting your question…") }
            if let n = laterCount { return Text("Split into ^[\(n) sub-question](inflect: true)") }
            return Text("Split your question")
        case .subQuestion:
            if active { return Text("Sub-question \(step.index ?? 1) of \(step.count ?? 1)") }
            return Text("Researched ^[\(step.count ?? 1) sub-question](inflect: true)")
        case .writing:
            return active ? Text("Writing…") : Text("Wrote the answer")
        }
    }
}
