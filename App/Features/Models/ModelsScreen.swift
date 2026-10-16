import BoarAppleAI
import BoarModels
import SwiftUI

/// The model catalog (android ModelsScreen.kt / ModelCatalogScreen.tsx): where more models come from (Hugging Face),
/// Apple's on-device model, then the answer models with their RAM fit, download, use and remove. Knowledge packs live on
/// the Documents screen; the embedding model is BOAR's own search engine, listed in Settings.
struct ModelsScreen: View {
    let controller: ModelsController

    var body: some View {
        List {
            Section {
                NavigationLink {
                    BrowseScreen(controller: controller)
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Discover GGUF Models")
                                .font(BrandFont.titleSmall)
                            Text("Browse Hugging Face models")
                                .font(BrandFont.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "sparkle.magnifyingglass")
                    }
                }
            }

            Section {
                AppleModelRow(controller: controller)
            } header: {
                Text("Built into iOS")
            }

            Section {
                ForEach(controller.answerModels) { asset in
                    CatalogRow(asset: asset, controller: controller)
                }
            } header: {
                Text("Answer Models")
            } footer: {
                Text("Verified local offline weights. Models run on this iPhone; one is loaded at a time.")
            }
        }
        .navigationTitle(AppScreen.models.title)
        .onAppear { controller.refresh() }
        .modelsToast(controller)
    }
}

/// Apple's on-device model, with its availability on this iPhone (iPhone 13: not eligible).
private struct AppleModelRow: View {
    let controller: ModelsController
    @Environment(\.boarTheme) private var theme
    @State private var availability = AppleModelAvailability.current

    private var active: Bool { controller.services.backend == .apple && availability.isAvailable }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label("Apple On-Device Model", systemImage: "apple.intelligence")
                    .font(BrandFont.titleSmall)
                Spacer()
                StatusBadge(state: active ? .active : availability.isAvailable ? .ready : .unavailable)
            }
            Text(availability.isAvailable
                 ? "Apple Intelligence's language model, already on this iPhone. Nothing to download."
                 : "\(availability.userMessage)")
                .font(BrandFont.caption)
                .foregroundStyle(.secondary)
            if availability.isAvailable && !active {
                if controller.activating == "apple" {
                    ProgressView("Loading model…").font(BrandFont.caption)
                } else {
                    Button("Use This Model") { controller.useApple() }
                        .buttonStyle(.bordered)
                        .disabled(controller.activating != nil)
                }
            } else if active {
                Label("Answering now", systemImage: "checkmark.circle.fill")
                    .font(BrandFont.caption)
                    .foregroundStyle(theme.accent)
            }
        }
        .padding(.vertical, 4)
        .task { availability = AppleModelAvailability.current }
    }
}

/// One catalog card (CatalogItemCard.tsx): name, kind, size, licence, RAM fit, description, then the download progress
/// or the action (download, retry, use) and remove.
struct CatalogRow: View {
    let asset: CatalogAsset
    let controller: ModelsController
    @Environment(\.boarTheme) private var theme
    @State private var confirmRemove = false
    @State private var confirmUnlist = false

    private var row: ModelsController.Row { controller.rows[asset.id] ?? .init() }
    private var present: Bool { controller.isPresent(asset) }
    private var corpus: Bool { asset.kind == .corpus }
    private var active: Bool { asset.kind == .llm ? asset.id == controller.activeLlm : present }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: asset.label)
                    .font(BrandFont.titleSmall)
                Spacer()
                StatusBadge(state: row.downloading ? .downloading : !present ? .notOnDisk : active ? .active : .cached)
            }
            HStack(spacing: 6) {
                Text(verbatim: FeatureFormat.megabytes(asset.sizeBytes))
                Text(verbatim: "·")
                Text(verbatim: asset.license).lineLimit(1)
                if asset.required {
                    Text(verbatim: "·")
                    Text("Default").foregroundStyle(theme.accentSecondary)
                }
            }
            .font(BrandFont.monoSmall)
            .foregroundStyle(.secondary)

            if asset.kind == .llm, controller.totalRamBytes > 0 {
                CompatibilityLabel(fit: Compatibility.compute(sizeBytes: asset.sizeBytes, deviceRamBytes: controller.totalRamBytes))
            }
            Text(verbatim: asset.description)
                .font(BrandFont.caption)
                .foregroundStyle(.secondary)
            if let error = row.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(BrandFont.caption)
                    .foregroundStyle(theme.danger)
            }
            if row.downloading {
                DownloadProgress(asset: asset, row: row) { controller.cancelDownload(asset) }
            } else {
                actions
            }
        }
        .padding(.vertical, 4)
        .confirmationDialog(corpus ? "Remove this knowledge pack?" : "Remove the model weights?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { controller.remove(asset) }
        } message: {
            Text(corpus
                 ? "This deletes the local dataset and frees \(FeatureFormat.megabytes(asset.sizeBytes)). Its topics will not be searchable offline until it's downloaded again."
                 : "This deletes the local weights file and frees \(FeatureFormat.megabytes(asset.sizeBytes)).")
        }
        .confirmationDialog("Remove from the list?", isPresented: $confirmUnlist, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { controller.removeFromList(asset) }
        } message: {
            Text("This model isn't downloaded. It leaves your list; you can add it again from the Hugging Face search.")
        }
    }

    @ViewBuilder private var actions: some View {
        HStack {
            if !present {
                Button(row.error != nil ? "Retry Download" : "Download", systemImage: row.error != nil ? "arrow.clockwise" : "arrow.down.circle") {
                    controller.download(asset)
                }
                .buttonStyle(.borderedProminent)
            } else if row.indexing {
                ProgressView("Building the knowledge index…").font(BrandFont.caption)
            } else if corpus {
                Label("Indexed in the offline knowledge base", systemImage: "checkmark.circle.fill")
                    .font(BrandFont.caption)
                    .foregroundStyle(theme.accent)
            } else if active {
                Label("Answering now", systemImage: "checkmark.circle.fill")
                    .font(BrandFont.caption)
                    .foregroundStyle(theme.accent)
            } else if controller.activating == asset.id {
                ProgressView("Loading model…").font(BrandFont.caption)
            } else {
                Button("Use This Model") { controller.use(asset) }
                    .buttonStyle(.bordered)
                    .disabled(controller.activating != nil)
            }
            Spacer()
            if present && !asset.required {
                Button("Remove", systemImage: "trash", role: .destructive) { confirmRemove = true }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(controller.activating != nil)
                    .accessibilityLabel("Remove \(asset.shortName)")
            } else if !present && controller.isDiscovered(asset) {
                Button("Remove from List", systemImage: "trash", role: .destructive) { confirmUnlist = true }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(asset.shortName) from the list")
            }
        }
        .font(BrandFont.captionSemibold)
    }
}

private struct DownloadProgress: View {
    let asset: CatalogAsset
    let row: ModelsController.Row
    let onCancel: () -> Void
    @Environment(\.boarTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: row.progress) {
                Text(row.verifying ? "Verifying…" : "Downloading")
                    .font(BrandFont.captionSemibold)
            } currentValueLabel: {
                HStack {
                    Text(verbatim: "\(FeatureFormat.megabytes(row.bytesWritten)) / \(FeatureFormat.megabytes(asset.sizeBytes))")
                    Spacer()
                    Text(verbatim: FeatureFormat.speed(row.speedBytesPerSec) ?? String(localized: "Calculating…"))
                    if let eta = FeatureFormat.eta(row.etaSeconds) {
                        Text("· \(eta) left")
                    }
                }
                .font(BrandFont.monoSmall)
                .monospacedDigit()
            }
            .tint(theme.accent)
            Button("Cancel Download", systemImage: "xmark.circle", role: .destructive, action: onCancel)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .accessibilityElement(children: .contain)
    }
}

/// The catalog's RAM-fit estimate for this iPhone (green / yellow / red).
private struct CompatibilityLabel: View {
    let fit: Compatibility

    var body: some View {
        switch fit {
        case .green: Label("Runs well on this device", systemImage: "checkmark.seal.fill").foregroundStyle(.green).font(BrandFont.captionSemibold)
        case .yellow: Label("Needs a lot of RAM", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(BrandFont.captionSemibold)
        case .red: Label("Too large for this device's RAM", systemImage: "xmark.octagon.fill").foregroundStyle(.red).font(BrandFont.captionSemibold)
        case .unknown: EmptyView()
        }
    }
}

struct StatusBadge: View {
    enum State { case downloading, notOnDisk, active, cached, ready, unavailable }
    let state: State
    @Environment(\.boarTheme) private var theme

    var body: some View {
        let (text, color): (LocalizedStringKey, Color) = switch state {
        case .downloading: ("Downloading", theme.accentSecondary)
        case .notOnDisk: ("Not on Device", .secondary)
        case .active: ("Active", theme.accent)
        case .cached: ("On Device", .secondary)
        case .ready: ("Ready", .secondary)
        case .unavailable: ("Unavailable", .secondary)
        }
        Text(text)
            .font(BrandFont.monoSmall.weight(.bold))
            .textCase(.uppercase)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: .capsule)
    }
}

extension View {
    /// The catalog's confirmations as a VoiceOver announcement and a short overlay.
    func modelsToast(_ controller: ModelsController) -> some View {
        overlay(alignment: .bottom) {
            if let message = controller.toast {
                Text(message)
                    .font(BrandFont.captionSemibold)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: message) {
                        AccessibilityNotification.Announcement(message).post()
                        try? await Task.sleep(for: .seconds(2))
                        withAnimation { controller.toast = nil }
                    }
            }
        }
    }
}
