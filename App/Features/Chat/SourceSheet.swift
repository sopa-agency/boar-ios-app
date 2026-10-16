import SwiftUI

/// The exact passage a numbered source gave the model.
struct SourceSheet: View {
    let source: ChatSource
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("From", value: String(localized: "Local index"))
                    if let sim = source.similarity {
                        LabeledContent("Match") {
                            Text(sim, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                        }
                    }
                    if let doc = source.docId, doc != source.title {
                        Text(doc).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                } header: {
                    Text(source.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                }
                Section("The passage BOAR read") {
                    Text(source.body)
                        .textSelection(.enabled)
                }
                if let url = source.url {
                    Section {
                        Link(destination: url) {
                            Label("Open the full article (needs internet)", systemImage: "safari")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Source \(source.number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: "\(source.title)\n\n\(source.body)")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark", action: close)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func close() {
        dismiss()
    }
}
