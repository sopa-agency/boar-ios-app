import SwiftUI

/// One measured step of an answer.
struct ReceiptRow: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        LabeledContent(label) {
            Text(verbatim: value).monospacedDigit()
        }
    }
}
