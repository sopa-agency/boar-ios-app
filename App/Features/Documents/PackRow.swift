import BoarModels
import SwiftUI

/// One part of the library: name, what it adds and its size (or the download progress), and one trailing accessory
/// (download, progress with cancel, preparing, or the installed checkmark). Delete is a swipe.
struct PackRow: View {
    let pack: CatalogAsset
    let controller: ModelsController
    /// An installed pack's "Licence and sources" (licence audit, Dec 5): opens that pack's notice, sources and licence links.
    var onLicence: ((String) -> Void)?
    @State private var confirmRemove = false

    private var row: ModelsController.Row { controller.rows[pack.id] ?? .init() }
    private var present: Bool { controller.isPresent(pack) }
    /// On the phone but not the catalog's edition or hash: Update (the old one works until the update is in).
    private var outdated: Bool { present && controller.outdated.contains(pack.id) }

    var body: some View {
        HStack {
            Label {
                VStack(alignment: .leading) {
                    Text(verbatim: pack.friendlyName)
                    subtitle
                        .font(.subheadline)
                        .monospacedDigit()
                    // A pack's description in the app's language, cut at 120 characters with "… more" (adam, Dec 7).
                    PackDescriptionText(asset: pack)
                        .font(.boar("ui.caption"))
                        .foregroundStyle(.boar(.secondary))
                    if present, !row.downloading, let onLicence {
                        Button { onLicence(pack.id) } label: {
                            HStack(spacing: 4) {
                                Text("Licence and sources")
                                Image(systemName: "chevron.right").imageScale(.small)
                            }
                            .font(.boar("ui.caption").bold())
                        }
                        .buttonStyle(.borderless)
                    }
                    if outdated, !row.downloading, !row.indexing {
                        Button("Update available · \(FeatureFormat.megabytes(pack.sizeBytes))", icon: Symbols.download, action: download)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            } icon: {
                Image(icon: Symbols.pack)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            accessory
        }
        .swipeActions(edge: .trailing) {
            if present && !pack.required && !row.indexing {
                Button("Delete", icon: Symbols.delete, role: .destructive, action: askRemove)
            }
        }
        .contextMenu {
            if present && !pack.required && !row.indexing {
                Button("Delete", icon: Symbols.delete, role: .destructive, action: askRemove)
            }
        }
        .confirmationDialog("Delete \(pack.friendlyName)?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: remove)
        } message: {
            Text("This frees \(FeatureFormat.megabytes(pack.sizeBytes)) on your \(Platform.deviceNoun). Its topics can't be searched until you download it again.")
        }
    }

    @ViewBuilder private var subtitle: some View {
        if row.downloading {
            CatalogDownloadProgress(asset: pack, row: row, showSpeed: controller.services.settings.showLiveStats)
        } else if row.indexing {
            Text("Preparing for search…")
                .foregroundStyle(.secondary)
        } else if let error = row.error {
            Text(verbatim: error)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            // "EN · 405 MB": the pack's language as a tag, then its size (android's card: kind, language, size, licence).
            Text(verbatim: [pack.languageChip, FeatureFormat.megabytes(pack.sizeBytes)].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var accessory: some View {
        if row.downloading {
            DownloadProgressButton(fraction: row.progress, onCancel: cancel)
        } else if row.indexing {
            ProgressView()
        } else if present {
            Image(icon: Symbols.active)
                .font(.title2)
                .foregroundStyle(.tint)
                .accessibilityLabel("Installed")
        } else if row.error != nil {
            Button("Retry Download", icon: Symbols.retry, action: download)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .font(.title2)
        } else {
            Button("Download \(pack.friendlyName)", icon: Symbols.download, action: download)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .font(.title2)
        }
    }

    private func download() { controller.download(pack) }
    private func cancel() { controller.cancelDownload(pack) }
    private func askRemove() { confirmRemove = true }
    private func remove() { controller.remove(pack) }
}
