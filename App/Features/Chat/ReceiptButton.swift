import SwiftUI

/// The answer's receipt (main's ReceiptToggle): "9.1 s · 10.4 tok/s", tapped open for the measured details.
struct ReceiptButton: View {
    let receipt: Receipt
    @State private var open = false

    var body: some View {
        Button(action: show) {
            Text("\(Receipt.seconds(receipt.totalMs)) · \(Receipt.rate(receipt.tokPerSec)) tok/s")
                .monospacedDigit()
                .lineLimit(1)
        }
        .accessibilityLabel(Text("Answered in \(Receipt.seconds(receipt.totalMs)) at \(Receipt.rate(receipt.tokPerSec)) tokens per second"))
        .accessibilityHint("Shows performance details")
        .sheet(isPresented: $open) {
            ReceiptDetails(receipt: receipt)
        }
    }

    private func show() {
        open = true
    }
}
