import SwiftUI

/// One "What's New"-style row on the welcome step: a tinted SF Symbol, a headline and a short explanation.
struct SetupFeatureRow: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbol: String

    var body: some View {
        Label {
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
        }
        .accessibilityElement(children: .combine)
    }
}
