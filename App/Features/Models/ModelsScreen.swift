import BoarAppleAI
import BoarModels
import SwiftUI

/// The answer models as a short list a lay user scans at a glance: the one in use, the others already on this iPhone
/// (tap to switch), the ones to download, and the ones too big for this iPhone tucked away; then the storage BOAR uses.
/// Knowledge packs live on the Documents screen; Hugging Face search is the toolbar's one action.
struct ModelsScreen: View {
    let controller: ModelsController

    @State private var detail: String?
    @State private var showBigger = false
    @State private var usedBytes: Int64?
    @State private var freeBytes: Int64?
    @State private var apple = AppleModelAvailability.current

    private var appleActive: Bool { controller.services.backend == .apple && apple.isAvailable }
    private var models: [CatalogAsset] { controller.answerModels }
    private var inUse: [CatalogAsset] { models.filter { $0.id == controller.activeLlm } }
    private var onPhone: [CatalogAsset] { models.filter { controller.isPresent($0) && $0.id != controller.activeLlm } }
    private var notOnPhone: [CatalogAsset] { models.filter { !controller.isPresent($0) } }
    private var available: [CatalogAsset] { notOnPhone.filter { fit($0) != .red } }
    private var tooBig: [CatalogAsset] { notOnPhone.filter { fit($0) == .red } }

    var body: some View {
        List {
            if appleActive || !inUse.isEmpty {
                Section("In Use") {
                    if appleActive { AppleModelRow(controller: controller, availability: apple) }
                    ForEach(inUse) { row($0) }
                }
            }

            if !onPhone.isEmpty || (apple.isAvailable && !appleActive) {
                Section("On This iPhone") {
                    if apple.isAvailable && !appleActive { AppleModelRow(controller: controller, availability: apple) }
                    ForEach(onPhone) { row($0) }
                }
            }

            if !available.isEmpty {
                // The list footer goes under the last section; an empty footer would still leave a gap.
                if tooBig.isEmpty && apple.isAvailable {
                    Section {
                        ForEach(available) { row($0) }
                    } header: {
                        Text("Available")
                    } footer: {
                        listFooter
                    }
                } else {
                    Section("Available") {
                        ForEach(available) { row($0) }
                    }
                }
            }

            if !tooBig.isEmpty || !apple.isAvailable {
                Section {
                    DisclosureGroup("Needs a Bigger iPhone", isExpanded: $showBigger) {
                        if !apple.isAvailable { AppleModelRow(controller: controller, availability: apple) }
                        ForEach(tooBig) { row($0) }
                    }
                } footer: {
                    listFooter
                }
            }

            Section("Storage") {
                VStack {
                    LabeledContent("Used by BOAR") {
                        storageValue(usedBytes)
                    }
                    if let usedBytes, let freeBytes, usedBytes + freeBytes > 0 {
                        Gauge(value: Double(usedBytes), in: 0...Double(usedBytes + freeBytes)) {
                            EmptyView()
                        }
                        .gaugeStyle(.linearCapacity)
                        .accessibilityHidden(true)
                    }
                }
                LabeledContent("Free on iPhone") {
                    storageValue(freeBytes)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(AppScreen.models.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    BrowseScreen(controller: controller)
                } label: {
                    Label("Find More Models", systemImage: "plus")
                }
            }
        }
        .navigationDestination(item: $detail) { id in
            if let asset = controller.items.first(where: { $0.id == id }) {
                ModelDetailScreen(asset: asset, controller: controller)
            }
        }
        .onAppear(perform: controller.refresh)
        .task(id: controller.present) { await measureStorage() }
        .debugPush("models-browse") { BrowseScreen(controller: controller) }
        .debugPush("model-detail") {
            if let asset = inUse.first ?? models.first { ModelDetailScreen(asset: asset, controller: controller) }
        }
        .modelsToast(controller)
    }

    private var listFooter: some View {
        Text("Models run on this iPhone. BOAR uses one at a time.")
    }

    private func row(_ asset: CatalogAsset) -> some View {
        CatalogRow(asset: asset, controller: controller) { detail = asset.id }
    }

    private func fit(_ asset: CatalogAsset) -> Compatibility {
        Compatibility.compute(sizeBytes: asset.sizeBytes, deviceRamBytes: controller.totalRamBytes)
    }

    @ViewBuilder private func storageValue(_ bytes: Int64?) -> some View {
        if let bytes {
            Text(bytes, format: .byteCount(style: .file))
                .monospacedDigit()
        } else {
            Text(verbatim: "—")
        }
    }

    private func measureStorage() async {
        apple = AppleModelAvailability.current
        // Both block (the free-space query waits on the system's cache-delete service): off the main actor.
        freeBytes = (try? await controller.services.background { _ in DeviceStorage.availableBytes() }) ?? nil
        usedBytes = try? await controller.services.background { $0.storageUsedBytes() }
    }
}
