import BoarModels
import SwiftUI

/// The catalog's RAM-fit estimate for this iPhone (green / yellow / red), with a distinct symbol for each.
struct CompatibilityLabel: View {
    let fit: Compatibility

    var body: some View {
        Group {
            switch fit {
            case .green: Label("Runs well on this device", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
            case .yellow: Label("Needs a lot of RAM", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            case .red: Label("Too large for this device's RAM", systemImage: "xmark.octagon.fill").foregroundStyle(.red)
            case .unknown: EmptyView()
            }
        }
        .font(.subheadline)
    }
}
