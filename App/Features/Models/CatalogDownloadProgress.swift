import BoarModels
import SwiftUI

/// A catalog download in progress: bytes, speed and time left, with cancel.
struct CatalogDownloadProgress: View {
    let asset: CatalogAsset
    let row: ModelsController.Row
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProgressView(value: row.progress) {
                Text(row.verifying ? "Verifying…" : "Downloading")
            } currentValueLabel: {
                HStack {
                    Text(verbatim: "\(FeatureFormat.megabytes(row.bytesWritten)) / \(FeatureFormat.megabytes(asset.sizeBytes))")
                    Spacer()
                    Text(verbatim: FeatureFormat.speed(row.speedBytesPerSec) ?? String(localized: "Calculating…"))
                    if let eta = FeatureFormat.eta(row.etaSeconds) {
                        Text("· \(eta) left")
                    }
                }
                .monospacedDigit()
            }
            Button("Cancel Download", systemImage: "xmark.circle", role: .destructive, action: onCancel)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .accessibilityElement(children: .contain)
    }
}
