import BoarModels
import SwiftUI

/// One catalog entry (CatalogItemCard.tsx): name, size, licence, RAM fit, description, then the download progress or
/// the actions (download, retry, use, remove).
struct CatalogRow: View {
    let asset: CatalogAsset
    let controller: ModelsController

    private var row: ModelsController.Row { controller.rows[asset.id] ?? .init() }
    private var present: Bool { controller.isPresent(asset) }
    private var active: Bool { asset.kind == .llm ? asset.id == controller.activeLlm : present }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent {
                StatusBadge(state: row.downloading ? .downloading : !present ? .notOnDisk : active ? .active : .cached)
            } label: {
                Text(verbatim: asset.label)
                    .font(.headline)
            }
            HStack(spacing: 4) {
                Text(verbatim: FeatureFormat.megabytes(asset.sizeBytes))
                Text(verbatim: "·")
                Text(verbatim: asset.license).lineLimit(1)
                if asset.required {
                    Text(verbatim: "·")
                    Text("Default")
                }
            }
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(.secondary)

            if asset.kind == .llm, controller.totalRamBytes > 0 {
                CompatibilityLabel(fit: Compatibility.compute(sizeBytes: asset.sizeBytes, deviceRamBytes: controller.totalRamBytes))
            }
            Text(verbatim: asset.description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let error = row.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
            if row.downloading {
                CatalogDownloadProgress(asset: asset, row: row, onCancel: cancel)
            } else {
                CatalogActions(asset: asset, controller: controller, row: row, present: present, active: active)
            }
        }
    }

    private func cancel() {
        controller.cancelDownload(asset)
    }
}
