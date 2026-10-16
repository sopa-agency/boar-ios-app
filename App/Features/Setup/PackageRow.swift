import BoarModels
import SwiftUI

/// One knowledge package to pick, with its download size and a checkmark on the chosen one.
struct PackageRow: View {
    let plan: PackagePlan
    let flow: SetupFlow

    private var selected: Bool { flow.package == plan.package }

    var body: some View {
        Button(action: choose) {
            HStack {
                VStack(alignment: .leading) {
                    Text(plan.package.title)
                        .font(.headline)
                    if flow.recommendedPackage == plan.package {
                        Label("Recommended", systemImage: "star.fill")
                            .font(.footnote)
                            .foregroundStyle(.tint)
                    }
                    Text(plan.package.body)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(plan.downloadBytes > 0 ? "\(Units.formatBytes(plan.downloadBytes)) to download · \(Units.formatBytes(plan.installedBytes)) on disk"
                                                : String(localized: "Already on this iPhone"))
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if plan.shortfallBytes > 0 {
                        Label("Not enough space: \(Units.formatBytes(plan.shortfallBytes)) more is needed.", systemImage: "externaldrive.badge.exclamationmark")
                            .font(.footnote)
                            .foregroundStyle(.red)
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
        flow.choosePackage(plan.package)
    }
}
