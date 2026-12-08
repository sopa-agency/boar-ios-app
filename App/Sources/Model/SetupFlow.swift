import BoarCore
import BoarLlama
import BoarModels
import BoarRAG
import Foundation
import Observation
import Synchronization

/// The two knowledge packages of setup (src/ui/flows/packages.ts): each is a catalog tier.
enum SetupPackage: String, CaseIterable, Identifiable, Sendable {
    case essential
    case encyclopedia

    var id: String { rawValue }
    var tierId: String { self == .essential ? "full" : "encyclopedia" }
    var title: String { self == .essential ? String(localized: "Essential") : String(localized: "Encyclopedia") }
    var body: String {
        self == .essential
            ? String(localized: "Answer and search models, plus core Wikipedia collections.")
            : String(localized: "Essential plus 50,000 Wikipedia articles, for broader questions.")
    }
}

/// One file of the install step, as its row shows it.
struct AssetProgress: Identifiable, Sendable {
    var asset: CatalogAsset
    var bytesDone: Int64 = 0
    var verifying = false
    var done = false
    var error: String?
    /// Not enough space: the step offers a smaller package.
    var storage = false

    var id: String { asset.id }
    var moving: Bool { !done && error == nil && (bytesDone > 0 || verifying) }
    var fraction: Double { done ? 1 : asset.sizeBytes > 0 ? min(max(Double(bytesDone) / Double(asset.sizeBytes), 0), 1) : 0 }
}

/// A package as its card shows it: what it adds, what is left to download, and whether it fits the free space.
struct PackagePlan: Identifiable, Sendable {
    var package: SetupPackage
    var assets: [CatalogAsset]
    var downloadBytes: Int64
    var installedBytes: Int64
    var shortfallBytes: Int64
    var id: SetupPackage { package }
}

enum IndexPhase: Sendable { case waiting, building, ready, error }

/// The first-run setup (port of android `SetupViewModel`, itself SetupWizardScreen.tsx): welcome with the phone's
/// numbers, the answer model (recommended by RAM), the knowledge package (recommended by free space), then the
/// downloads (background URLSession: resumable, verified, retried) and the search index, ending on a summary.
@MainActor
@Observable
final class SetupFlow {
    enum Step: Int, Sendable { case welcome = 1, model, knowledge, install }

    private(set) var step: Step = .welcome
    let totalRamBytes: Int64
    private(set) var freeDiskBytes: Int64 = -1
    private(set) var models: [CatalogAsset] = []
    private(set) var recommendedId: String?
    private(set) var chosenId: String?
    private(set) var plans: [PackagePlan] = []
    private(set) var recommendedPackage: SetupPackage?
    private(set) var package: SetupPackage = .essential
    /// The topic packs offered as pills in the package step, in the setup language, and the ones picked (adam, Dec 7).
    private(set) var topics: [CatalogAsset] = []
    private(set) var topicIds: Set<String> = []
    /// BOAR was opened after a download failed (adam, Dec 7): setup keeps going under the chat, which doesn't answer yet.
    private(set) var openedEarly = false
    /// Setup was opened early when this process started: the app opens on the chat with its banner, not on setup.
    private(set) var openedEarlyAtStart = false
    private(set) var downloads: [AssetProgress] = []
    /// Measured download time left, once 5 s of bytes came in.
    private(set) var etaSeconds: Int?
    /// No byte for a minute while downloading: offer to restart the downloads.
    private(set) var stalled = false
    private(set) var indexPhase: IndexPhase = .waiting
    private(set) var indexDone = 0
    private(set) var indexTotal = 0
    private(set) var indexTitle = ""
    private(set) var indexEtaSeconds: Int?
    private(set) var indexError: String?
    /// Setup was in its install step when the process ended: the app opens on it.
    private(set) var unfinished = false
    /// Step 4's guide (SetupGuide): its pages, the one on screen, and whether the download's details show in its place.
    private(set) var pages: [SetupGuide.Page] = []
    private(set) var guidePage = 0
    private(set) var details = false
    /// The files page's picks and their import into Personal Files.
    let files: SetupFiles

    @ObservationIgnored let services: BoarServices
    /// A UI audit's setup (`-uiScreen setup…`, DEBUG): drawn and walked like the real one, but it never downloads,
    /// builds the index, resumes an unfinished setup, or writes or removes setup_progress.json. Step 3's download
    /// button does nothing here: step 4 opens only through `setup-install`, `setup-index` and `setup-guide-*`. On a
    /// phone that is already set up, a page of the guide opened this way used to save step 4, and the next launch
    /// resumed a real download of the recommended model.
    @ObservationIgnored let preview: Bool
    @ObservationIgnored private var job: Task<Void, Never>?
    /// Which install `job` belongs to: a job replaced by a new install must not clear its successor.
    @ObservationIgnored private var jobGeneration = 0
    @ObservationIgnored private var stallWatch: Task<Void, Never>?
    @ObservationIgnored private var packageChosen = false
    @ObservationIgnored private var answerChosen = false
    @ObservationIgnored private var rateStart: (bytes: Int64, at: Date)?
    @ObservationIgnored private var lastMove = (bytes: Int64(0), at: Date())
    @ObservationIgnored private var indexStart: (done: Int, at: Date)?
    /// The newest `refreshPlans()`: an older scan that finishes later is dropped.
    @ObservationIgnored private var plansToken = 0
    private static let stallSeconds: TimeInterval = 60

    init(services: BoarServices, preview: Bool = DebugLaunch.previewsSetup) {
        self.services = services
        self.preview = preview
        files = SetupFiles(services: services, preview: preview)
        totalRamBytes = services.totalRamBytes
        // Only the built-in suggested models: models added from Hugging Face come in through Models.
        let added = Set(services.discovered().map(\.id))
        // A model too big for this phone isn't offered (adam, Dec 3), unless it's already on the phone.
        let onPhone = Set(services.catalog.setupModels.filter { FileManager.default.fileExists(atPath: services.assets.fileURL(of: $0).path) }.map(\.id))
        models = BoarModels.SetupModel.forSetup(services.catalog.setupModels.filter { !added.contains($0.id) }, totalRamBytes: totalRamBytes, present: onPhone)
        // The setup language's own model for a Portuguese user (LFM3-1.7B-BR, adam Dec 8), else Qwen3 by RAM.
        let rec = BoarModels.SetupModel.recommended(services.catalog.setupModels, totalRamBytes: totalRamBytes, language: Self.language(services))
        recommendedId = rec?.id
        chosenId = rec?.id
        pages = Self.guidePages(lockOn: Self.lockOn(services))
        restore()
        openedEarlyAtStart = openedEarly
        // Process killed in step 4: pick up there, once the plans settled the package. Files already in are skipped and
        // the index skips what it has.
        unfinished = step == .install && !preview
        // Opened early before the process ended: the download picks up again under the chat, whatever step it was left
        // on (android SetupViewModel init: `if (openedEarly) install()`). Back on the packages and killed, the chat would
        // otherwise wait on a setup nothing runs.
        let resume = unfinished || (openedEarly && !preview)
        Task {
            await updatePlans()
            if resume { install() }
        }
        watchStall()
        files.indexBuilding = { [weak self] in self?.indexPhase == .building }
        // Picks an earlier run didn't finish importing.
        files.importQueued()
    }

    var allPresent: Bool { !downloads.isEmpty && downloads.allSatisfy(\.done) }
    var failed: [AssetProgress] { downloads.filter { $0.error != nil } }
    /// Files are still coming in and nothing has failed.
    var transferring: Bool { !downloads.isEmpty && !allPresent && failed.isEmpty }
    var totalBytes: Int64 { downloads.reduce(0) { $0 + $1.asset.sizeBytes } }
    var doneBytes: Int64 { downloads.reduce(0) { $0 + ($1.done ? $1.asset.sizeBytes : $1.bytesDone) } }
    var finished: Bool { indexPhase == .ready }
    /// Open BOAR: once finished, or once something failed (adam, Dec 7: "until no failure, leave it blocked").
    var canOpen: Bool { finished || !failed.isEmpty || indexPhase == .error }
    /// Back to the packages from the download (adam, Dec 7): only once it stopped, failed or stalled; never while it runs, while
    /// the index builds or once finished.
    var canGoBackToPackages: Bool { (!transferring || stalled) && indexPhase != .building && !finished }
    /// Setup runs under the chat (opened after a failure) and hasn't finished: the chat doesn't answer yet.
    var pending: Bool { openedEarly && !finished }
    var chosenModel: CatalogAsset? { chosenId.flatMap(services.catalog.byId) }

    /// The RAM-fit verdict, the same one the Models screen shows.
    func fit(_ m: CatalogAsset) -> Compatibility { Compatibility.compute(sizeBytes: m.sizeBytes, deviceRamBytes: totalRamBytes) }
    func isCompact(_ m: CatalogAsset) -> Bool { m.answerTier == .compact }

    /// The guide's page on screen; Ready past the end.
    var page: SetupGuide.Page { pages.indices.contains(guidePage) ? pages[guidePage] : .ready }

    // MARK: navigation

    /// Also refreshes the recommendation: a language picked on the welcome page picks its own model (LFM3-BR for pt).
    func next() {
        refreshPlans()
        setStep(Step(rawValue: min(step.rawValue + 1, 3)) ?? .knowledge)
    }

    /// Step 2's Continue (rc3, spec 7): with room for the Encyclopedia there's nothing to choose, so it downloads it
    /// straight away; without room, step 3 offers the packages, the difference spelled out.
    func continueFromModel() {
        Task {
            await updatePlans()
            let encyclopedia = plans.first { $0.package == .encyclopedia }
            // Topic pills to pick: the package step shows even when the Encyclopedia fits.
            if SetupKnowledge.skipChoice(encyclopediaShortfall: encyclopedia?.shortfallBytes) && topics.isEmpty {
                package = .encyclopedia
                install()
            } else {
                next()
            }
        }
    }

    /// Open BOAR after a failure: setup stays (its progress, the retry), the chat shows it in a banner.
    func openEarly() {
        openedEarly = true
        details = false
        save()
    }

    /// A topic pill: picked or not.
    func toggleTopic(_ id: String) {
        if topicIds.contains(id) { topicIds.remove(id) } else { topicIds.insert(id) }
        refreshPlans()
        save()
    }

    /// The language setup offers packs for: the one picked in Settings, else the phone's ("pt" gets the Portuguese core).
    private var setupLanguage: String { Self.language(services) }
    private static func language(_ services: BoarServices) -> String { services.settings.languageId ?? Locale.preferredLanguages.first ?? "en" }

    /// A package's own size on its card: its packs in the setup language, without the models or the picked topics.
    func packageBytes(_ p: SetupPackage) -> Int64 { SetupKnowledge.packsBytes(packsOf(p)) }

    /// The install button's total: the chosen package's packs and the picked topics, whether or not already on the phone.
    var chosenPacksBytes: Int64 { SetupKnowledge.packsBytes(packsOf(package), topics: topicIds.compactMap(services.catalog.byId)) }

    private func packsOf(_ p: SetupPackage) -> [CatalogAsset] {
        (services.catalog.tier(p.tierId)?.packIdsFor(setupLanguage) ?? []).compactMap(services.catalog.byId)
    }
    func back() { setStep(Step(rawValue: max(step.rawValue - 1, 1)) ?? .welcome) }

    private func setStep(_ s: Step) {
        step = s
        save()
    }

    func guideNext() { setGuide(guidePage + 1) }
    func guideBack() { setGuide(guidePage - 1) }
    func guideTo(_ p: SetupGuide.Page) { if let i = pages.firstIndex(of: p) { setGuide(i) } }
    func showDetails(_ on: Bool) { details = on }

    private func setGuide(_ i: Int) {
        guidePage = min(max(i, 0), max(pages.count - 1, 0))
        details = false
        save()
    }

    /// The lock page only when the lock was off as this setup started (a setup run again from Settings may find it on);
    /// iOS has no notification page. No Plugins page: as a fresh install (Starter) saw it before profiles went (android
    /// 9aa8596e, 2.1.0).
    private static func guidePages(lockOn: Bool) -> [SetupGuide.Page] {
        SetupGuide.pages(experimental: false, pinSetBefore: lockOn, notifications: false)
    }

    private static func lockOn(_ services: BoarServices) -> Bool {
        services.settings.jsonValue(forKey: AppLock.settingsKey)?.boolValue ?? false
    }

    func choose(_ id: String) {
        answerChosen = true
        chosenId = id
        refreshPlans()
        save()
    }

    func choosePackage(_ p: SetupPackage) {
        packageChosen = true
        package = p
        save()
    }

    /// Settings → Recovery: the wizard from step 1 again.
    func restart() {
        job?.cancel()
        job = nil
        step = .welcome
        openedEarly = false
        downloads = []
        indexPhase = .waiting
        indexError = nil
        stalled = false
        pages = Self.guidePages(lockOn: Self.lockOn(services))
        guidePage = 0
        details = false
        refreshPlans()
        save()
    }

    /// Setup is over (finished, or left from Settings): the next start doesn't resume it.
    func forget() {
        stallWatch?.cancel()
        if !preview { try? FileManager.default.removeItem(at: AppPaths.setupProgress) }
        files.setupEnded()
    }

    // MARK: packages

    /// The package's files: the required ones (search model), the chosen answer model and the tier's collections.
    private func assetsOf(_ p: SetupPackage) -> [CatalogAsset] {
        let catalog = services.catalog
        let chosen = chosenId.flatMap(catalog.byId)
        let packs = packsOf(p)
        let picked = topicIds.compactMap(catalog.byId)
        var seen = Set<String>()
        return (catalog.models.filter { $0.required && $0.kind != .llm } + (chosen.map { [$0] } ?? []) + packs + picked).filter { seen.insert($0.id).inserted }
    }

    /// Sizes, free space and the recommendation (the biggest package that fits), recomputed when the choice changes.
    func refreshPlans() {
        Task { await updatePlans() }
    }

    /// `refreshPlans()` as a step to wait on. The free-space query and the file checks run off the main actor: they
    /// block on disk and on the system's cache-delete service (launch microhangs on the iPhone 13).
    private func updatePlans() async {
        plansToken += 1
        let token = plansToken
        // The pills follow the setup language: a pick from the other language is dropped.
        let offered = PackTopic.offered(services.catalog, language: setupLanguage)
        topics = offered
        topicIds = topicIds.filter { id in offered.contains { $0.id == id } }
        // The recommended answer model follows a language change on the welcome page, until the user picks one.
        let rec = BoarModels.SetupModel.recommended(services.catalog.setupModels, totalRamBytes: totalRamBytes, language: setupLanguage)?.id ?? recommendedId
        recommendedId = rec
        if !answerChosen { chosenId = rec }
        let packages = SetupPackage.allCases.map { ($0, assetsOf($0)) }
        let wanted = packages.flatMap(\.1)
        let (free, present) = await diskScan(wanted)
        guard token == plansToken else { return }
        freeDiskBytes = free
        plans = packages.map { p, assets in
            let download = assets.filter { !present.contains($0.id) }.reduce(Int64(0)) { $0 + $1.sizeBytes }
            return PackagePlan(package: p, assets: assets, downloadBytes: download, installedBytes: assets.reduce(0) { $0 + $1.sizeBytes },
                               shortfallBytes: free >= 0 ? max(0, download - free) : 0)
        }
        let best = (plans.last { $0.shortfallBytes == 0 } ?? plans.first)?.package
        recommendedPackage = best
        if !packageChosen, let best { package = best }
    }

    /// Free bytes (-1 when unknown) and which of `assets` are on disk, read off the main actor.
    private func diskScan(_ assets: [CatalogAsset]) async -> (free: Int64, present: Set<String>) {
        let scan = try? await services.background { s in
            (DiskSpace.freeBytes(at: s.filesDir) ?? -1, Set(assets.filter { s.assets.status($0).present }.map(\.id)))
        }
        return scan ?? (-1, [])
    }

    /// The ids of `assets` on disk, read off the main actor.
    private func presentIds(_ assets: [CatalogAsset]) async -> Set<String> {
        (try? await services.background { s in Set(assets.filter { s.assets.status($0).present }.map(\.id)) }) ?? []
    }

    // MARK: install

    /// Step 3 → 4: downloads what is missing, then builds the index.
    func install() {
        if preview { return }
        // After a failure the other files keep downloading; Install with a new choice starts over from the bytes on disk.
        job?.cancel() // a new choice replaces an install still running after a failure
        jobGeneration += 1
        let generation = jobGeneration
        let assets = assetsOf(package)
        if let id = chosenId { services.settings.setActiveModelId("llm", id) }
        job = Task {
            defer { if generation == self.jobGeneration { self.job = nil } }
            // The file checks run off the main actor; the rows show once they're known.
            let present = await presentIds(assets)
            if Task.isCancelled { return }
            let previous = downloads
            downloads = assets.map { a in
                if var p = previous.first(where: { $0.asset.id == a.id }) {
                    p.error = nil
                    p.storage = false
                    // A file that went missing since (the search model behind a failed index) downloads again.
                    if p.done && !present.contains(a.id) { p.done = false; p.bytesDone = 0 }
                    return p
                }
                return AssetProgress(asset: a, done: present.contains(a.id))
            }
            step = .install
            stalled = false
            save()
            rateStart = nil
            lastMove = (doneBytes, Date())
            for a in assets {
                if Task.isCancelled { return }
                if await presentIds([a]).contains(a.id) {
                    update(a.id) { $0.done = true; $0.bytesDone = a.sizeBytes }
                    continue
                }
                // A failed file doesn't stop the others (adam, Dec 7: a rate limit on one shouldn't hold the rest); out of
                // space, the rest wouldn't fit either.
                if await !fetch(a), failed.contains(where: \.storage) { return }
            }
            if Task.isCancelled { return }
            // The index waits until every file is in: Try Again downloads the failed ones, then it runs.
            if failed.isEmpty { await index() }
        }
    }

    /// One file, with up to three quiet retries when the connection stalls (the bytes already in are kept).
    private func fetch(_ a: CatalogAsset) async -> Bool {
        var attempt = 0
        let throttle = Throttle(interval: 0.25)
        while true {
            do {
                try await services.downloads.download(a, store: services.assets, filesDir: services.filesDir, catalog: services.catalog) { p in
                    // At most 4 screen updates a second.
                    guard throttle.ready(force: p.verifying || p.bytesDone >= p.bytesTotal) else { return }
                    Task { @MainActor in
                        self.update(a.id) { $0.bytesDone = p.bytesDone; $0.verifying = p.verifying }
                        self.moved()
                    }
                }
                update(a.id) { $0.done = true; $0.bytesDone = a.sizeBytes; $0.verifying = false }
                moved()
                refreshPlans()
                // The search model may have just arrived: picked files can go in before the index starts.
                files.importQueued()
                return true
            } catch is CancellationError {
                return false
            } catch {
                let transient: Bool
                if let e = error as? AssetStore.DownloadError {
                    switch e {
                    case .paused, .network: transient = true
                    default: transient = false
                    }
                } else {
                    transient = true
                }
                attempt += 1
                if transient && attempt <= 3 {
                    try? await Task.sleep(for: .seconds(5 * attempt))
                    if Task.isCancelled { return false }
                    continue
                }
                let storage: Bool = if case .storage = error as? AssetStore.DownloadError { true } else { false }
                update(a.id) { $0.error = DownloadErrorText.message(error); $0.verifying = false; $0.storage = storage }
                return false
            }
        }
    }

    private func moved() {
        let now = Date()
        let bytes = doneBytes
        if bytes != lastMove.bytes { lastMove = (bytes, now) }
        let start = rateStart ?? (bytes, now)
        rateStart = start
        let elapsed = now.timeIntervalSince(start.at)
        let bps = Double(bytes - start.bytes) / max(elapsed, 1)
        etaSeconds = elapsed >= 5 && bps > 0 ? Int(Double(totalBytes - bytes) / bps) : nil
        stalled = false
    }

    /// No byte for a minute while a download runs: offer to restart (the Expo wizard's STALL_MS).
    private func watchStall() {
        stallWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard let self else { return }
                let running = self.job != nil && self.step == .install && !self.allPresent
                let stalled = running && Date().timeIntervalSince(self.lastMove.at) > Self.stallSeconds
                if stalled != self.stalled { self.stalled = stalled }
            }
        }
    }

    /// Back in the app: retry what retrying can fix (stalls, network), as the Expo wizard does on AppState active.
    func onForeground() {
        refreshPlans()
        if step == .install && job == nil && !failed.isEmpty && !failed.contains(where: \.storage) { install() }
    }

    /// "Restart downloads": drops the running transfer and starts again from the bytes on disk.
    func restartDownloads() {
        job?.cancel()
        job = nil
        install()
    }

    /// Try Again after a failed download, or (BOAR Simple) after a failed index: the old library error leaves the screen
    /// while the files are checked again.
    func retry() {
        if job == nil && !preview && indexPhase == .error {
            indexPhase = .waiting
            indexError = nil
        }
        install()
    }

    /// Runs the index again after it failed.
    func retryIndex() {
        if job != nil || preview { return }
        jobGeneration += 1
        let generation = jobGeneration
        job = Task {
            defer { if generation == self.jobGeneration { self.job = nil } }
            await index()
        }
    }

    /// A smaller package after a storage failure.
    func smallerPackage() {
        job?.cancel()
        job = nil
        choosePackage(.essential)
        downloads = []
        setStep(.knowledge)
    }

    private func update(_ id: String, _ change: (inout AssetProgress) -> Void) {
        guard let i = downloads.firstIndex(where: { $0.asset.id == id }) else { return }
        change(&downloads[i])
    }

    // MARK: index

    private func index() async {
        indexPhase = .building
        indexError = nil
        indexStart = nil
        let services = services
        guard let emb = services.installed(.embedding).first else { return indexFailed(String(localized: "The search model is missing.")) }
        let throttle = Throttle(interval: 0.25)
        let stop = StopFlag()
        let work = Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
            let embedder: LlamaSession
            do {
                embedder = try await LlamaSession.load(path: services.fileOf(emb).path(percentEncoded: false), params: EngineParams.embedder)
            } catch {
                return .failure(error)
            }
            do {
                var collections: [SeedCorpus.Collection] = []
                if let url = AppPaths.bundled("corpus", ext: "json"), let text = try? String(contentsOf: url, encoding: .utf8) {
                    collections.append(SeedCorpus.Collection(id: SeedCorpus.builtin, docs: try SeedCorpus.docs(collectionId: SeedCorpus.builtin, json: text)))
                }
                for p in services.catalog.corpusCatalog where p.format != "sqlite-pack" && services.isPresent(p) {
                    do {
                        let text = try String(contentsOf: services.fileOf(p), encoding: .utf8)
                        collections.append(SeedCorpus.Collection(id: p.id, docs: try SeedCorpus.docs(collectionId: p.id, json: text)))
                    } catch {
                        collections.append(SeedCorpus.Collection(id: p.id, docs: [], error: error.localizedDescription))
                    }
                }
                _ = try await SeedCorpus(kb: services.knowledgeBase, embed: { try await embedder.embed($0) }).seed(collections, onProgress: { p in
                    guard throttle.ready(force: p.done >= p.total) else { return }
                    Task { @MainActor in self.indexProgress(p) }
                }, shouldStop: { stop.value })
                services.reloadPacks()
                await embedder.close()
                // BOAR's own guide and FAQ: the search model is here now (BoarServices.syncBoarPack).
                _ = await services.syncBoarPack()
                return .success(())
            } catch {
                await embedder.close()
                return .failure(error)
            }
        }
        // Cancelling setup (Restart, Recovery) stops the seeding between documents; the embedder is always closed.
        let result = await withTaskCancellationHandler { await work.value } onCancel: { stop.set(true) }
        switch result {
        case .success: indexPhase = .ready
        case .failure(let e): indexFailed(e.localizedDescription)
        }
        // Picked files waited for the index.
        files.importQueued()
    }

    private func indexProgress(_ p: SeedCorpus.Progress) {
        let now = Date()
        let start = indexStart ?? (p.done, now)
        indexStart = start
        let elapsed = now.timeIntervalSince(start.at)
        let indexed = p.done - start.done
        indexEtaSeconds = elapsed >= 3 && indexed >= 5 ? Int(Double(p.total - p.done) * elapsed / Double(indexed)) : nil
        indexDone = p.done
        indexTotal = p.total
        indexTitle = p.title
    }

    private func indexFailed(_ message: String) {
        indexPhase = .error
        indexError = message
    }

    // MARK: persistence (setup_progress.json, same keys as Android)

    private func restore() {
        guard let data = try? Data(contentsOf: AppPaths.setupProgress), let o = JSONValue(jsonString: String(decoding: data, as: UTF8.self)) else { return }
        packageChosen = o["packageChosen"]?.boolValue ?? false
        answerChosen = o["answerChosen"]?.boolValue ?? false
        if let id = o["chosenId"]?.stringValue, !id.isEmpty, let m = services.catalog.byId(id) {
            if !models.contains(where: { $0.id == m.id }) { models.append(m) }
            if answerChosen { chosenId = id }
        }
        step = Step(rawValue: min(max(o["step"]?.intValue ?? 1, 1), 4)) ?? .welcome
        if let p = o["packageId"]?.stringValue.flatMap(SetupPackage.init(rawValue:)) { package = p }
        topicIds = Set(o["topicIds"]?.arrayValue?.compactMap(\.stringValue) ?? [])
        openedEarly = o["openedEarly"]?.boolValue ?? false
        // A lock turned on from the guide keeps its page: the pages after it don't shift. The guide opens on its first page.
        let resumed = SetupGuide.resume(experimental: LabsBuild.experimental, pinPage: o["pinPage"]?.boolValue, pinSetNow: Self.lockOn(services),
                                        notifications: false, page: nil)
        pages = resumed.pages
        guidePage = resumed.index
    }

    private func save() {
        if preview { return }
        let o: JSONValue = .object([
            "step": JSONValue(step.rawValue), "packageId": .string(package.rawValue), "chosenId": .string(chosenId ?? ""),
            "packageChosen": .bool(packageChosen), "answerChosen": .bool(answerChosen),
            "guidePage": .string(page.rawValue), "pinPage": .bool(pages.contains(.pin)),
            "topicIds": .array(topicIds.sorted().map(JSONValue.string)), "openedEarly": .bool(openedEarly),
        ])
        try? Data(o.jsonString.utf8).write(to: AppPaths.setupProgress, options: .atomic)
    }
}

#if DEBUG
extension SetupFlow {
    /// UI audit (`-uiScreen setup-install / setup-index`): step 4 mid-download or mid-index, without the network.
    func debugShowInstall(indexing: Bool) {
        let assets = assetsOf(package)
        downloads = assets.enumerated().map { i, a in
            if indexing || i == 0 { return AssetProgress(asset: a, bytesDone: a.sizeBytes, done: true) }
            return AssetProgress(asset: a, bytesDone: i == 1 ? Int64(Double(a.sizeBytes) * 0.38) : 0)
        }
        step = .install
        etaSeconds = indexing ? nil : 312
        if indexing {
            indexPhase = .building
            indexDone = 1_840
            indexTotal = 6_200
            indexTitle = "Photosynthesis"
            indexEtaSeconds = 95
        }
    }
}
#endif

#if DEBUG
extension SetupFlow {
    /// UI audit (`-uiScreen setup-failed / setup-nospace`): the download stopped on a network error, or on a full disk.
    func debugShowFailure(noSpace: Bool) {
        debugShowInstall(indexing: false)
        let error: Error = noSpace
            ? AssetStore.DownloadError.storage(message: "", refused: StorageBudget.Refused(
                reason: .disk, projectedBytes: 0, message: "", neededBytes: 1_300_000_000, freeDiskBytes: 400_000_000))
            : AssetStore.DownloadError.network("offline")
        update(downloads[1].asset.id) { $0.error = DownloadErrorText.message(error); $0.storage = noSpace }
    }
}
#endif

/// Lets through at most one call per `interval` (and every forced one), from any thread.
final class Throttle: Sendable {
    private let interval: TimeInterval
    private let last = Mutex<Date>(.distantPast)

    init(interval: TimeInterval) { self.interval = interval }

    func ready(force: Bool = false) -> Bool {
        last.withLock { last in
            let now = Date()
            guard force || now.timeIntervalSince(last) >= interval else { return false }
            last = now
            return true
        }
    }
}
