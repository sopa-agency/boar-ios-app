import BoarModels
import SwiftUI

/// The RAM-fit verdict for this iPhone as one small line ("May be slow on this iPhone"), outline symbol in its status color.
struct CompatibilityLabel: View {
    let fit: Compatibility

    var body: some View {
        if let text = fit.plainLabel, let symbol = fit.symbol {
            Label(text, systemImage: symbol)
                .font(.footnote)
                .foregroundStyle(fit.color)
        }
    }
}

/// A model row's one secondary line: what it is for and its size, or, when the fit is tight, the fit verdict and the
/// size in the status color ("May be slow on this iPhone · 2.5 GB" after a caution symbol), so a row never stacks two lines.
struct ModelSummaryLine: View {
    let asset: CatalogAsset
    let fit: Compatibility
    let showsFit: Bool

    private var size: String { FeatureFormat.megabytes(asset.sizeBytes) }

    var body: some View {
        Group {
            if showsFit, let label = fit.plainLabel, let symbol = fit.symbol {
                Text("\(Image(systemName: symbol)) \(Text(label)) · \(size)")
                    .foregroundStyle(fit.color)
            } else {
                Text(verbatim: "\(asset.plainPurpose) · \(size)")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .monospacedDigit()
    }
}
