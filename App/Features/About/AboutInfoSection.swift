import SwiftUI

/// One topic on the About screen: a symbol and title, then a paragraph.
struct AboutInfoSection: View {
    let title: LocalizedStringKey
    let symbol: String
    let text: LocalizedStringKey

    var body: some View {
        Section {
            VStack(alignment: .leading) {
                Label(title, systemImage: symbol)
                    .font(.headline)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
