import SwiftUI

/// One knowledge package to pick: the selection circle on the left edge, its name with the recommended badge, what it
/// adds and its size, and a warning only when it doesn't fit the free space.
struct PackageRow: View {
    let plan: PackagePlan
    let flow: SetupFlow

    private var selected: Bool { flow.package == plan.package }

    private var size: String {
        if plan.downloadBytes == 0 { return String(localized: "Already on this iPhone") }
        if plan.downloadBytes == plan.installedBytes { return FeatureFormat.megabytes(plan.downloadBytes) }
        return String(localized: "\(FeatureFormat.megabytes(plan.downloadBytes)) to download")
    }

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
                            Text(plan.package.title)
                            if flow.recommendedPackage == plan.package {
                                Text("\(Image(systemName: Symbols.recommended)) Recommended")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tint)
                            }
                        }
                        Text(verbatim: "\(plan.package.body) · \(size)")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        if plan.shortfallBytes > 0 {
                            Label("Needs \(FeatureFormat.megabytes(plan.shortfallBytes)) more free space", systemImage: Symbols.caution)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    }
                } icon: {
                    Image(systemName: plan.package == .essential ? Symbols.pack : Symbols.library)
                        .foregroundStyle(.tint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func choose() {
        flow.choosePackage(plan.package)
    }
}
