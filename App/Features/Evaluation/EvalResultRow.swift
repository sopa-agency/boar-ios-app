import BoarCore
import SwiftUI

/// One benchmark answer: the question and model with its outcome and time; a tap shows the measurements and the answer.
struct EvalResultRow: View {
    let row: JSONValue
    @Binding var expanded: String?

    private var key: String { "\(row["configId"]?.stringValue ?? "")/\(row["queryId"]?.stringValue ?? "")" }
    private var open: Bool { expanded == key }
    private var outcome: String { row["outcome"]?.stringValue ?? "" }

    private var outcomeSymbol: (name: String, color: Color, label: LocalizedStringKey) {
        switch outcome {
        case "failure": (Symbols.error, .red, "Failed")
        case "cancelled": (Symbols.caution, .orange, "Cancelled")
        default: (Symbols.fits, .green, "Answered")
        }
    }

    private var summary: String {
        let rate = row["tokPerSec"]?.doubleValue.map {
            "\($0.formatted(.number.precision(.fractionLength(1)))) t/s"
        }
        return [row["configLabel"]?.stringValue, FeatureFormat.milliseconds(row["totalLatencyMs"]?.doubleValue), rate]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private var facts: String {
        let titles = row["retrievedTitles"]?.arrayValue?.compactMap(\.stringValue) ?? []
        return [row["modelId"]?.stringValue ?? "—", row["taskType"]?.stringValue ?? "—", row["modelResidency"]?.stringValue ?? "—",
                row["retrievalUsed"]?.boolValue == true ? titles.prefix(2).joined(separator: ", ") : String(localized: "no retrieval")]
            .joined(separator: " · ")
    }

    private var timings: String {
        "load \(FeatureFormat.milliseconds(row["modelLoadMs"]?.doubleValue)) · first word \(FeatureFormat.milliseconds(row["ttftMs"]?.doubleValue))"
    }

    private var answer: String {
        outcome == "failure" ? (row["errorMessage"]?.stringValue ?? "") : (row["answer"]?.stringValue ?? "")
    }

    var body: some View {
        let status = outcomeSymbol
        Button(action: toggle) {
            VStack(alignment: .leading) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading) {
                        Text(verbatim: row["queryId"]?.stringValue ?? "")
                            .lineLimit(1)
                        Text(verbatim: summary)
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: status.name)
                        .foregroundStyle(status.color)
                        .accessibilityLabel(status.label)
                }
                if open {
                    Text(verbatim: "\(facts)\n\(timings)")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Text(verbatim: answer)
                        .font(.subheadline)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(open ? "Hides the details" : "Shows the details and the answer")
    }

    private func toggle() {
        withAnimation(.snappy) { expanded = open ? nil : key }
    }
}
