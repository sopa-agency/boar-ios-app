import SwiftUI

/// A note on an answer: stopped by the user, or a research step cut short.
struct MessageNote: View {
    let symbol: String
    let text: LocalizedStringKey

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.footnote)
            .foregroundStyle(.orange)
    }
}
