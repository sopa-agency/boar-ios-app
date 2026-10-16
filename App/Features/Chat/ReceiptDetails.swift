import SwiftUI

/// main's receiptDetails: what the answer took, step by step.
struct ReceiptDetails: View {
    let receipt: Receipt
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let model = receipt.model { ReceiptRow(label: "Model", value: model) }
                if let load = receipt.loadMs { ReceiptRow(label: "Model load", value: Receipt.seconds(load)) }
                if let search = receipt.retrievalMs { ReceiptRow(label: "Search", value: Receipt.seconds(search)) }
                if let prefill = receipt.prefillMs { ReceiptRow(label: "Reading sources", value: Receipt.seconds(prefill)) }
                if let context = receipt.contextTokens { ReceiptRow(label: "Context", value: tokenCount(context)) }
                ReceiptRow(label: "Start", value: Receipt.seconds(receipt.ttftMs))
                ReceiptRow(label: "Speed", value: String(localized: "\(Receipt.rate(receipt.tokPerSec)) tok/s (~\(Receipt.words(receipt.tokPerSec)) words/s)"))
                ReceiptRow(label: "Generated", value: tokenCount(receipt.tokens))
                ReceiptRow(label: "Total", value: Receipt.seconds(receipt.totalMs))
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Performance details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark", action: close)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func tokenCount(_ tokens: Int) -> String {
        String(localized: "\(tokens) tokens (~\(Receipt.words(Double(tokens))) words)")
    }

    private func close() {
        dismiss()
    }
}
