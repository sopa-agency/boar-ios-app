import SwiftUI

/// A linear capacity gauge for RAM or disk use against BOAR's budget.
struct UsageGauge: View {
    let label: LocalizedStringKey
    let symbol: String
    let used: Int64
    let total: Int64

    private var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    var body: some View {
        Gauge(value: min(fraction, 1)) {
            Label(label, systemImage: symbol)
        } currentValueLabel: {
            Text(LiveStats.usage(used, total)).monospacedDigit()
        }
        .tint(fraction > 1 ? .red : .accentColor)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(LiveStats.usage(used, total)))
    }
}
