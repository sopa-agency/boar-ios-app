import BoarModels
import SwiftUI

/// One model's facts behind the list row (progressive disclosure): what it is for, the fit on this iPhone, size and
/// license, the model's name (plus its catalog label, speed and description with technical details on), its page, and delete.
struct ModelDetailScreen: View {
    let asset: CatalogAsset
    let controller: ModelsController
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemove = false

    private var present: Bool { controller.isPresent(asset) }
    private var active: Bool { asset.id == controller.activeLlm }
    /// Settings > Advanced > Show Technical Details: the catalog name, the speed and the engine's description.
    private var technicalDetails: Bool { controller.services.settings.showLiveStats }
    private var fit: Compatibility { Compatibility.compute(sizeBytes: asset.sizeBytes, deviceRamBytes: controller.totalRamBytes) }

    /// The Hugging Face repo page ("https://huggingface.co/owner/repo"), not the file itself.
    private var modelPage: URL? {
        guard let url = URL(string: asset.sourceUrl), url.host() == "huggingface.co" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2 else { return nil }
        return URL(string: "https://huggingface.co/\(parts[0])/\(parts[1])")
    }

    var body: some View {
        Form {
            Section {
                Label {
                    Text(verbatim: asset.plainPurpose)
                } icon: {
                    Image(systemName: asset.symbol)
                        .foregroundStyle(.tint)
                }
            } footer: {
                if technicalDetails { Text(verbatim: asset.description) }
            }

            Section {
                if let label = fit.plainLabel, let symbol = fit.symbol {
                    // Inline symbol: a Label as LabeledContent's value lays the row out several hundred points tall.
                    LabeledContent("Memory") {
                        Text("\(Image(systemName: symbol)) \(Text(label))")
                            .foregroundStyle(fit.color)
                    }
                }
                LabeledContent("Model", value: asset.modelName ?? asset.label)
                LabeledContent("Size", value: asset.sizeBytes.formatted(.byteCount(style: .file)))
                if technicalDetails {
                    LabeledContent("File", value: asset.label)
                    if let speed = asset.capabilities?.estimatedTokensPerSecond, speed > 0 {
                        LabeledContent("Speed on Phones", value: String(localized: "About \(Int(speed.rounded())) tokens per second"))
                    }
                }
                LabeledContent("License", value: asset.license)
            }

            Section {
                if present && !active && asset.kind == .llm {
                    Button("Use This Model", systemImage: Symbols.active, action: use)
                        .disabled(controller.activating != nil)
                }
                if let modelPage {
                    Link(destination: modelPage) {
                        Label("Model Page", systemImage: "safari")
                    }
                }
            }

            if present && !asset.required {
                Section {
                    Button(role: .destructive, action: askRemove) {
                        Label("Delete Model", systemImage: Symbols.delete)
                            .foregroundStyle(.red)
                    }
                    .disabled(controller.activating != nil)
                }
            }
        }
        .navigationTitle(asset.friendlyName)
        .inlineNavigationTitle()
        .confirmationDialog("Delete \(asset.friendlyName)?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: remove)
        } message: {
            Text("This frees \(FeatureFormat.megabytes(asset.sizeBytes)) on your \(Platform.deviceNoun). You can download it again later.")
        }
    }

    private func use() { controller.use(asset) }
    private func askRemove() { confirmRemove = true }

    private func remove() {
        controller.remove(asset)
        dismiss()
    }
}
