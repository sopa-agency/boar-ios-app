import BoarModels
import SwiftUI

/// A catalog entry's actions: download or retry, use, and remove (with a confirmation).
struct CatalogActions: View {
    let asset: CatalogAsset
    let controller: ModelsController
    let row: ModelsController.Row
    let present: Bool
    let active: Bool
    @State private var confirmRemove = false
    @State private var confirmUnlist = false

    private var corpus: Bool { asset.kind == .corpus }

    var body: some View {
        HStack {
            if !present {
                Button(row.error != nil ? "Retry Download" : "Download",
                       systemImage: row.error != nil ? "arrow.clockwise" : "arrow.down.circle", action: download)
                    .buttonStyle(.borderedProminent)
            } else if row.indexing {
                ProgressView("Building the knowledge index…")
            } else if corpus {
                Label("Indexed in the offline knowledge base", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
            } else if active {
                Label("Answering now", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
            } else if controller.activating == asset.id {
                ProgressView("Loading model…")
            } else {
                Button("Use This Model", action: use)
                    .buttonStyle(.bordered)
                    .disabled(controller.activating != nil)
            }
            Spacer()
            if present && !asset.required {
                Button("Remove \(asset.shortName)", systemImage: "trash", role: .destructive, action: askRemove)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(controller.activating != nil)
                    .confirmationDialog(corpus ? "Remove this knowledge pack?" : "Remove the model weights?", isPresented: $confirmRemove, titleVisibility: .visible) {
                        Button("Remove", role: .destructive, action: remove)
                    } message: {
                        Text(corpus
                             ? "This deletes the local dataset and frees \(FeatureFormat.megabytes(asset.sizeBytes)). Its topics will not be searchable offline until it's downloaded again."
                             : "This deletes the local weights file and frees \(FeatureFormat.megabytes(asset.sizeBytes)).")
                    }
            } else if !present && controller.isDiscovered(asset) {
                Button("Remove \(asset.shortName) from the list", systemImage: "trash", role: .destructive, action: askUnlist)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .confirmationDialog("Remove from the list?", isPresented: $confirmUnlist, titleVisibility: .visible) {
                        Button("Remove", role: .destructive, action: unlist)
                    } message: {
                        Text("This model isn't downloaded. It leaves your list; you can add it again from the Hugging Face search.")
                    }
            }
        }
        .font(.subheadline)
    }

    private func download() { controller.download(asset) }
    private func use() { controller.use(asset) }
    private func askRemove() { confirmRemove = true }
    private func remove() { controller.remove(asset) }
    private func askUnlist() { confirmUnlist = true }
    private func unlist() { controller.removeFromList(asset) }
}
