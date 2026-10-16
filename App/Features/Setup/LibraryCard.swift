import SwiftUI

/// One "book cover" in the welcome step's fanned stack: an SF Symbol, a title and a one-line description.
struct LibraryCard: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbol: String
    let fill: Color
    let ink: Color
    var width: CGFloat = 236
    var height: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading) {
            Image(systemName: symbol)
                .font(.title2)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(title)
                .font(.title3.bold())
            Text(detail)
                .font(.footnote)
                .opacity(0.8)
        }
        .foregroundStyle(ink)
        .padding(18)
        .frame(width: width, height: height, alignment: .leading)
        // Opaque: the tint sits on the system background so the covers behind never show through.
        .background {
            RoundedRectangle(cornerRadius: 18).fill(Color(.systemBackground))
            RoundedRectangle(cornerRadius: 18).fill(fill)
        }
        .accessibilityElement(children: .combine)
    }
}
