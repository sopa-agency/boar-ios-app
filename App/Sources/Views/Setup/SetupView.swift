import BoarModels
import SwiftUI

/// The first-run setup (android SetupScreen / SetupWizardScreen.tsx): welcome with this iPhone's numbers, the answer
/// model (recommended by RAM), the knowledge package (recommended by free space), then the downloads and the library
/// index, ending on "Open BOAR". Everything after it works offline.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    let flow: SetupFlow

    var body: some View {
        NavigationStack {
            Group {
                switch flow.step {
                case .welcome: WelcomeStep(flow: flow)
                case .model: ModelStep(flow: flow)
                case .knowledge: KnowledgeStep(flow: flow)
                case .install: InstallStep(flow: flow)
                }
            }
            .scrollContentBackground(.hidden)
            .background { AmbientBackground() }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    StepIndicator(step: flow.step)
                }
                if flow.step == .model || flow.step == .knowledge {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Back", systemImage: "chevron.backward") { withAnimation { flow.back() } }
                    }
                }
                if model.setupFromApp && flow.step != .install {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Back to the App") { model.finishSetup() }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        // Downloads go fastest with BOAR open: keep the screen on while setup runs.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: scenePhase) { _, phase in if phase == .active { flow.onForeground() } }
    }
}

private struct StepIndicator: View {
    let step: SetupFlow.Step
    private var name: String {
        switch step {
        case .welcome: String(localized: "Start")
        case .model: String(localized: "Model")
        case .knowledge: String(localized: "Knowledge")
        case .install: String(localized: "Install")
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                ForEach(1...4, id: \.self) { i in
                    Capsule()
                        .fill(i <= step.rawValue ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                        .frame(width: i == step.rawValue ? 22 : 8, height: 6)
                }
            }
            Text(name).font(BrandFont.captionMedium).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(step.rawValue) of 4: \(name)"))
    }
}

/// A full-width primary button pinned to the bottom of a step.
private struct BottomAction: View {
    let title: LocalizedStringKey
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(BrandFont.bodyMedium)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(!enabled)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}

// MARK: step 1

private struct WelcomeStep: View {
    let flow: SetupFlow
    @Environment(\.boarTheme) private var theme

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Image("Brand/mascot")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 112, height: 112)
                        .accessibilityHidden(true)
                    Text(verbatim: "BOAR").font(BrandFont.headline)
                    Text("Offline research assistant")
                        .font(BrandFont.captionMedium)
                        .foregroundStyle(theme.accent)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            Section("How it works") {
                Text("AI research that runs entirely on your iPhone. Once it is set up it works without internet, your questions never leave the phone, and every answer shows the sources behind it.")
                    .font(BrandFont.body)
            }
            Section("This iPhone") {
                LabeledContent("Memory", value: Units.formatBytes(flow.totalRamBytes))
                LabeledContent("Free space", value: flow.freeDiskBytes >= 0 ? Units.formatBytes(flow.freeDiskBytes) : "—")
                LabeledContent("Runs on", value: String(localized: "Right on this iPhone"))
            }
            .font(BrandFont.body)
        }
        .safeAreaInset(edge: .bottom) {
            BottomAction(title: "Get Started") { withAnimation { flow.next() } }
        }
    }
}

// MARK: step 2

private struct ModelStep: View {
    let flow: SetupFlow

    var body: some View {
        List {
            Section {
                ForEach(flow.models) { m in
                    ModelChoiceRow(model: m, flow: flow)
                }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Choose the answer model").font(BrandFont.title).foregroundStyle(.primary)
                    Text("It writes the answers on this iPhone. You can change it later in Models.").font(BrandFont.caption)
                }
                .textCase(nil)
                .padding(.bottom, 8)
            } footer: {
                if let rec = flow.recommendedId.flatMap({ id in flow.models.first { $0.id == id } }), flow.isCompact(rec) {
                    Text("This iPhone has \(Units.formatBytes(flow.totalRamBytes)) of memory, so Fast is selected. You can still choose More accurate.")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            BottomAction(title: "Continue", enabled: flow.chosenId != nil) { withAnimation { flow.next() } }
        }
    }
}

private struct ModelChoiceRow: View {
    let model: CatalogAsset
    let flow: SetupFlow

    private var selected: Bool { flow.chosenId == model.id }
    private var tierName: String { flow.isCompact(model) ? String(localized: "Fast") : String(localized: "More accurate") }
    private var tierSub: String { flow.isCompact(model) ? String(localized: "Quicker answers, less memory") : String(localized: "Better answers, a bit slower") }

    var body: some View {
        Button {
            flow.choose(model.id)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(model.answerTier == nil ? model.shortName : tierName).font(BrandFont.bodyMedium)
                        if flow.recommendedId == model.id {
                            Text("Recommended")
                                .font(BrandFont.captionSemibold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.tint.opacity(0.15), in: .capsule)
                                .foregroundStyle(.tint)
                        }
                    }
                    Text(model.answerTier == nil ? model.description : tierSub).font(BrandFont.caption).foregroundStyle(.secondary)
                    Text(verbatim: "\(shortModelLabel(model.label)) · \(Units.formatBytes(model.sizeBytes))")
                        .font(BrandFont.monoSmall)
                        .foregroundStyle(.secondary)
                    if flow.isHeavy(model) {
                        Label("May be slow on this iPhone: it needs most of its memory.", systemImage: "exclamationmark.triangle")
                            .font(BrandFont.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: step 3

private struct KnowledgeStep: View {
    let flow: SetupFlow

    private var plan: PackagePlan? { flow.plans.first { $0.package == flow.package } }

    var body: some View {
        List {
            Section {
                ForEach(flow.plans) { p in
                    PackageRow(plan: p, flow: flow)
                }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Choose your knowledge").font(BrandFont.title).foregroundStyle(.primary)
                    Text("Everything is downloaded once and then works offline.").font(BrandFont.caption)
                }
                .textCase(nil)
                .padding(.bottom, 8)
            }
        }
        .safeAreaInset(edge: .bottom) {
            let bytes = plan?.downloadBytes ?? 0
            BottomAction(title: bytes > 0 ? "Download \(Units.formatBytes(bytes))" : "Continue", enabled: (plan?.shortfallBytes ?? 0) == 0) {
                withAnimation { flow.install() }
            }
        }
    }
}

private struct PackageRow: View {
    let plan: PackagePlan
    let flow: SetupFlow

    private var selected: Bool { flow.package == plan.package }

    var body: some View {
        Button {
            flow.choosePackage(plan.package)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(plan.package.title).font(BrandFont.bodyMedium)
                        if flow.recommendedPackage == plan.package {
                            Text("Recommended")
                                .font(BrandFont.captionSemibold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.tint.opacity(0.15), in: .capsule)
                                .foregroundStyle(.tint)
                        }
                    }
                    Text(plan.package.body).font(BrandFont.caption).foregroundStyle(.secondary)
                    Text(plan.downloadBytes > 0 ? "\(Units.formatBytes(plan.downloadBytes)) to download · \(Units.formatBytes(plan.installedBytes)) on disk"
                                                : String(localized: "Already on this iPhone"))
                        .font(BrandFont.monoSmall)
                        .foregroundStyle(.secondary)
                    if plan.shortfallBytes > 0 {
                        Label("Not enough space: \(Units.formatBytes(plan.shortfallBytes)) more is needed.", systemImage: "externaldrive.badge.exclamationmark")
                            .font(BrandFont.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: step 4

private struct InstallStep: View {
    @Environment(AppModel.self) private var model
    let flow: SetupFlow

    var body: some View {
        List {
            if flow.finished {
                DoneSection(flow: flow)
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(flow.allPresent ? "Organizing BOAR's library" : "Installing").font(BrandFont.title)
                        Text(flow.allPresent
                             ? "BOAR is sorting the articles it downloaded so it can find them fast. No internet needed."
                             : "This is the only time BOAR uses the internet. Downloads continue in the background.")
                            .font(BrandFont.caption)
                            .foregroundStyle(.secondary)
                        if !flow.allPresent {
                            ProgressView(value: flow.totalBytes > 0 ? Double(flow.doneBytes) / Double(flow.totalBytes) : 0) {
                                Text("\(Units.formatBytes(flow.doneBytes)) of \(Units.formatBytes(flow.totalBytes))").font(BrandFont.monoSmall)
                            } currentValueLabel: {
                                if let eta = flow.etaSeconds { Text("About \(max(1, eta / 60)) min left").font(BrandFont.caption) }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Files") {
                    ForEach(flow.downloads) { d in
                        DownloadRow(progress: d)
                    }
                    IndexRow(flow: flow)
                }
                if flow.stalled {
                    Section {
                        Button("Restart Downloads", systemImage: "arrow.clockwise") { flow.restartDownloads() }
                    } footer: {
                        Text("Downloads not moving? Restarting keeps the bytes already on the iPhone.")
                    }
                }
                if !flow.failed.isEmpty {
                    Section {
                        Button("Try Again", systemImage: "arrow.clockwise") { flow.retry() }
                        if flow.failed.contains(where: \.storage) && flow.package == .encyclopedia {
                            Button("Choose a Smaller Package", systemImage: "arrow.down.right.and.arrow.up.left") { flow.smallerPackage() }
                        }
                    } header: {
                        Text("A download failed")
                    }
                }
                if flow.indexPhase == .error {
                    Section {
                        Button("Try Again", systemImage: "arrow.clockwise") { flow.retryIndex() }
                    } header: {
                        Text("Organizing the library failed")
                    } footer: {
                        Text(flow.indexError ?? "")
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if flow.finished {
                BottomAction(title: "Open BOAR") { model.finishSetup() }
            }
        }
        .onChange(of: flow.finished) { _, done in
            if done { AccessibilityNotification.Announcement(String(localized: "Setup finished. BOAR is ready.")).post() }
        }
    }
}

private struct DownloadRow: View {
    let progress: AssetProgress

    private var category: String {
        switch progress.asset.kind {
        case .llm: String(localized: "Answer model")
        case .embedding: String(localized: "Search model")
        case .corpus: String(localized: "Knowledge")
        }
    }

    private var status: String {
        if progress.error != nil { return String(localized: "Failed") }
        if progress.done { return String(localized: "Ready") }
        if progress.verifying { return String(localized: "Checking") }
        if progress.bytesDone > 0 { return progress.fraction.formatted(.percent.precision(.fractionLength(0))) }
        return String(localized: "Waiting")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(category).font(BrandFont.captionMedium).foregroundStyle(.secondary)
                    Text(progress.asset.shortName).font(BrandFont.body).lineLimit(1)
                }
                Spacer()
                if progress.done {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                } else if progress.error != nil {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red).accessibilityHidden(true)
                }
                Text(status).font(BrandFont.monoSmall).foregroundStyle(.secondary).monospacedDigit()
            }
            if progress.moving {
                ProgressView(value: progress.fraction)
            }
            if let error = progress.error {
                Text(error).font(BrandFont.caption).foregroundStyle(.red)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct IndexRow: View {
    let flow: SetupFlow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Library").font(BrandFont.captionMedium).foregroundStyle(.secondary)
                    Text("Organizing the knowledge packs").font(BrandFont.body)
                }
                Spacer()
                switch flow.indexPhase {
                case .waiting: Text("Waiting").font(BrandFont.monoSmall).foregroundStyle(.secondary)
                case .building: ProgressView().controlSize(.small)
                case .ready: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .error: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                }
            }
            if flow.indexPhase == .building && flow.indexTotal > 0 {
                ProgressView(value: Double(flow.indexDone), total: Double(max(flow.indexTotal, 1))) {
                    Text("\(flow.indexDone) of \(flow.indexTotal) articles").font(BrandFont.monoSmall)
                } currentValueLabel: {
                    Text(flow.indexTitle).font(BrandFont.caption).lineLimit(1)
                }
            } else if flow.indexPhase == .waiting {
                Text("Starts when every file is on the iPhone").font(BrandFont.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DoneSection: View {
    let flow: SetupFlow

    var body: some View {
        Section {
            VStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("Ready").font(BrandFont.titleLarge)
                Text("Everything runs offline from now on.").font(BrandFont.body).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .listRowBackground(Color.clear)
        }
        Section("On this iPhone") {
            if let m = flow.chosenModel {
                LabeledContent("Answer model", value: shortModelLabel(m.label))
            }
            LabeledContent("Knowledge", value: flow.package.title)
            LabeledContent("Library") { Text("\(flow.indexTotal) articles ready to search") }
        }
        .font(BrandFont.body)
    }
}
