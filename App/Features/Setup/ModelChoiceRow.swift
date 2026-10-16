import BoarModels
import SwiftUI

/// One answer model to pick, with a checkmark on the chosen one.
struct ModelChoiceRow: View {
    let model: CatalogAsset
    let flow: SetupFlow

    private var selected: Bool { flow.chosenId == model.id }
    private var tierName: String { flow.isCompact(model) ? String(localized: "Fast") : String(localized: "More accurate") }
    private var tierSub: String { flow.isCompact(model) ? String(localized: "Quicker answers, less memory") : String(localized: "Better answers, a bit slower") }

    var body: some View {
        Button(action: choose) {
            HStack {
                VStack(alignment: .leading) {
                    Text(model.answerTier == nil ? model.shortName : tierName)
                        .font(.headline)
                    if flow.recommendedId == model.id {
                        Label("Recommended", systemImage: "star.fill")
                            .font(.footnote)
                            .foregroundStyle(.tint)
                    }
                    Text(model.answerTier == nil ? model.description : tierSub)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(verbatim: "\(shortModelLabel(model.label)) · \(Units.formatBytes(model.sizeBytes))")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if flow.isHeavy(model) {
                        Label("May be slow on this iPhone: it needs most of its memory.", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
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

    private func choose() {
        flow.choose(model.id)
    }
}
