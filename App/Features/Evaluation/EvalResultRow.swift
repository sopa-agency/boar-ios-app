import BoarCore
import SwiftUI

/// One evaluation answer: query and config, outcome, measurements, and the answer (tap expands it).
struct EvalResultRow: View {
    let row: JSONValue
    @Binding var expanded: String?

    private var key: String { "\(row["configId"]?.stringValue ?? "")/\(row["queryId"]?.stringValue ?? "")" }
    private var open: Bool { expanded == key }
    private var outcome: String { row["outcome"]?.stringValue ?? "—" }
    private var outcomeStyle: Color {
        switch outcome {
        case "failure": .red
        case "cancelled": .orange
        default: .green
        }
    }

    private var facts: String {
        let titles = row["retrievedTitles"]?.arrayValue?.compactMap(\.stringValue) ?? []
        return [row["modelId"]?.stringValue ?? "—", row["taskType"]?.stringValue ?? "—", row["modelResidency"]?.stringValue ?? "—",
                row["retrievalUsed"]?.boolValue == true ? titles.prefix(2).joined(separator: ", ") : String(localized: "no retrieval")]
            .joined(separator: " · ")
    }

    private var timings: String {
        let rate = row["tokPerSec"]?.doubleValue.map {
            "\($0.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US_POSIX")))) t/s"
        } ?? "—"
        return rate + " · load \(FeatureFormat.milliseconds(row["modelLoadMs"]?.doubleValue)) · TTFT \(FeatureFormat.milliseconds(row["ttftMs"]?.doubleValue))"
            + " · total \(FeatureFormat.milliseconds(row["totalLatencyMs"]?.doubleValue))"
    }

    private var answer: String {
        outcome == "failure" ? (row["errorMessage"]?.stringValue ?? "") : (row["answer"]?.stringValue ?? "")
    }

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent {
                    Text(verbatim: outcome.uppercased())
                        .font(.footnote)
                        .foregroundStyle(outcomeStyle)
                } label: {
                    Text(verbatim: "\(row["queryId"]?.stringValue ?? "") · \(row["configLabel"]?.stringValue ?? "")")
                        .font(.subheadline)
                        .lineLimit(1)
                }
                Text(verbatim: facts)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(verbatim: timings)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Text(verbatim: answer)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(open ? nil : 3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(open ? "Collapses the answer" : "Shows the whole answer")
    }

    private func toggle() {
        withAnimation(.snappy) { expanded = open ? nil : key }
    }
}
