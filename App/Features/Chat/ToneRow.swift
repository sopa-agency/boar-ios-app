import BoarAnswer
import SwiftUI

/// One answer style: its emoji, name and what it does, with a checkmark on the current one.
struct ToneRow: View {
    let tone: Personality
    let selected: Bool
    let onSelect: (String) -> Void

    /// The native app's wording where it differs from the shared catalog.
    private var detail: String {
        tone.id == "succinct" ? String(localized: "Fastest — 2–3 brief paragraphs or bullets, no preamble.") : tone.description
    }

    var body: some View {
        Button(action: select) {
            HStack {
                Label {
                    VStack(alignment: .leading) {
                        Text(tone.label)
                        Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                } icon: {
                    Text(tone.icon).accessibilityHidden(true)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .bold()
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func select() {
        onSelect(tone.id)
    }
}
