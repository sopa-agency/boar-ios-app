import BoarModels
import SwiftUI

/// One answer model to pick: the selection circle on the left edge, its friendly name with the recommended badge,
/// one line on what it's for and its size (the fit verdict instead when it isn't a comfortable fit).
struct ModelChoiceRow: View {
    let model: CatalogAsset
    let flow: SetupFlow

    private var selected: Bool { flow.chosenId == model.id }
    private var fit: Compatibility { flow.fit(model) }

    var body: some View {
        Button(action: choose) {
            HStack {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .accessibilityHidden(true)
                Label {
                    VStack(alignment: .leading) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: model.friendlyName)
                                .foregroundStyle(fit == .red ? .secondary : .primary)
                            if flow.recommendedId == model.id {
                                Text("\(Image(systemName: Symbols.recommended)) Recommended")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                        }
                        if let name = model.modelName {
                            Text(verbatim: name)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        ModelSummaryLine(asset: model, fit: fit, showsFit: fit == .yellow || fit == .red)
                    }
                } icon: {
                    Image(systemName: model.symbol)
                        .foregroundStyle(.tint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(fit == .red && !selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func choose() {
        flow.choose(model.id)
    }
}
