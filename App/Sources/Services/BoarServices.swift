import BoarAnswer
import BoarCore
import BoarLlama
import BoarModels
import BoarRAG
import BoarRemote
import Foundation
import os
import Synchronization

/// Everything the screens share, opened once per process (port of android `BoarServices.kt`): settings, the catalog
/// (built-in plus models added from Hugging Face), the knowledge base and chats on one SQLite connection, the installed
/// knowledge packs, the embedder, the retriever and the generation model host.
///
/// Thread-safe: immutable references plus lock-protected caches. Blocking SQLite work must run off the main actor
/// (`AppModel` creates this on a background task; `ChatController` goes through `background { }`).
final class BoarServices: @unchecked Sendable {
    static let defaultPersonalityId = "detailed"
    private static let log = BoarLog.logger("app")

    let filesDir: URL
    let settings: AppSettings
    let personalities: Personalities
    let suggestions: Suggestions
    let topology: CpuTopology
    let totalRamBytes: Int64
    let knowledgeBase: KnowledgeBase
    let chats: ChatStore
    let loadGuard: LoadGuard
    /// What the last process's end tells LoadGuard (updated, reinstalled, or ended off screen).
    let exits: ExitRecord
    let packs: PackRegistry
    let embedder: EmbedderHost
    let lexicon: LexiconStore
    let retriever: Retriever
    /// Read more sources (S1-1000, `SearchArm`): more of the top articles, over the same knowledge base, packs and search
    /// model as `retriever`. Used only on a 12 GB phone: the chat with the switch on, and Deep Research.
    let moreOfArticle: MoreOfArticle
    let host: SessionHost
    let assets: AssetStore
    let downloads: BackgroundDownloads
    /// Boar Avatars: what using the app unlocks, counted on the device.
    let vault: TruffleVault
    /// Stops the chat's answer and queue before a model is unloaded, removed or reconfigured (android `stopAnswersAndWait`).
    let answers = AnswerStopper()

    private let baseCatalog: Catalog
    private let catalogLock = OSAllocatedUnfairLock<Catalog?>(initialState: nil)
    private let kbDb: SqliteDatabase

    init(filesDir: URL = AppPaths.filesDir) throws {
        self.filesDir = filesDir
        let settings = AppSettings(store: UserDefaultsKeyValueStore(defaults: AppPaths.defaults))
        self.settings = settings
        // 2.1.0 has no profiles: the one-time migration, before anything reads a setting (android 44bb63d0).
        settings.retireProfiles()
        DebugLog.start(settings: settings)
        baseCatalog = try Catalog.bundled()
        var personalities = try Personalities.bundled()
        // The native app starts on Detailed (the Expo app on Succinct); a style the user picked is kept.
        personalities.defaultId = Self.defaultPersonalityId
        self.personalities = personalities
        suggestions = try Suggestions.bundled()
        topology = CpuTopology.read()
        totalRamBytes = DebugLaunch.ramBytes ?? DeviceMemory.totalBytes

        kbDb = try SqliteDatabase(path: AppPaths.knowledgeBase.path(percentEncoded: false))
        knowledgeBase = try KnowledgeBase(db: kbDb)
        chats = try ChatStore(db: kbDb)
        loadGuard = LoadGuard(store: FileMarkerStore(url: AppPaths.loadMarker), ledger: SettingsLoadLedger(settings: settings))
        // An update, a reinstall or a swipe during a load isn't a load kill (android ExitReason, BOAR-36).
        let exits = ExitRecord(defaults: AppPaths.defaults, install: Bundle.main.bundlePath)
        self.exits = exits
        loadGuard.exitWasNotLoadKill = { exits.notALoadKill(since: $0) }

        let catalog = Self.withDiscovered(baseCatalog)
        catalogLock.withLock { $0 = catalog }
        let embeddingSha = catalog.models.first { $0.kind == .embedding && $0.required }?.sha256 ?? ""
        packs = PackRegistry(filesDir: filesDir, embeddingSha: embeddingSha)
        embedder = EmbedderHost(filesDir: filesDir)
        lexicon = LexiconStore()
        let packs = packs, embedder = embedder, lexicon = lexicon
        let catalogBox = catalogLock
        retriever = Retriever(
            kb: knowledgeBase,
            packs: { packs.open(catalog: catalogBox.withLock { $0 } ?? catalog) },
            embed: { text in try await embedder.embed(text, catalog: catalogBox.withLock { $0 } ?? catalog) },
            lexicon: { lexicon.lexicon },
            // BOAR Simple's guide is the only truthful answer to "what can you do?" and the like, named BOAR or not.
            selfQuestions: Edition.isSimple,
            // The search model's own similarity floors (bge-small's today).
            floors: SearchModelFloors.forModel(embeddingSha)
        )
        moreOfArticle = MoreOfArticle(
            kb: knowledgeBase,
            packs: { packs.open(catalog: catalogBox.withLock { $0 } ?? catalog) },
            embed: { text in try await embedder.embed(text, catalog: catalogBox.withLock { $0 } ?? catalog) }
        )
        host = SessionHost(settings: settings, loadGuard: loadGuard, topology: topology, totalRamBytes: totalRamBytes, filesDir: filesDir) {
            catalogBox.withLock { $0 } ?? catalog
        }
        assets = AssetStore(filesDir: filesDir, catalog: catalog, log: { Self.log.info("\($0, privacy: .public)") })
        downloads = BackgroundDownloads.shared
        vault = TruffleVault(settings: settings)
    }

    // MARK: catalog

    /// The built-in catalog plus the models added from Hugging Face (listed after it, never twice).
    var catalog: Catalog { catalogLock.withLock { $0 } ?? baseCatalog }

    /// An engine setting changed (Engine Tweaks, Settings' Reset to Auto): the model reloads with it on the next answer
    /// (android `reloadForTweaks`, 5707a9f8). An answer being written stops first, so the unload doesn't cut it
    /// mid-sentence. Marked on the host first, so a model an answer kept (or one that wouldn't stop) reloads at the next
    /// load that finds it idle (android BOAR-97). A task of its own: leaving the page that made the change doesn't cancel it.
    func reloadForTweaks() {
        let host = self.host
        let answers = self.answers
        host.settingsChanged()
        Task {
            if await answers.stopAndWait() { await host.unload(onlyIfIdle: true) }
        }
    }

    /// A source under an answer, read whole from the phone (SourceArticle): the pack article or the user's file. Nil
    /// when its pack or collection is gone. Database work: call it off the main actor.
    func readSource(docId: String, title: String) -> SourceArticle.Article? {
        SourceArticle.read(docId: docId, title: title, kb: knowledgeBase, packs: packs.open(catalog: catalog))
    }

    /// Models added from the Hugging Face search (discoveredModels.ts, same file as the Expo app).
    func discovered() -> [CatalogAsset] {
        Self.readDiscovered()
    }

    func addDiscovered(_ asset: CatalogAsset) {
        catalogLock.withLock { current in
            var all = Self.readDiscovered()
            // Stamped only when new (android BoarServices.addDiscovered): adding it again keeps its place in Recently Added.
            if !all.contains(where: { $0.id == asset.id }) {
                all.append(asset)
                settings.stampModel(AppSettings.modelAdded, asset.id)
            }
            Self.writeDiscovered(all)
            current = Self.withDiscovered(baseCatalog)
        }
    }

    func removeDiscovered(_ id: String) {
        catalogLock.withLock { current in
            Self.writeDiscovered(Self.readDiscovered().filter { $0.id != id })
            current = Self.withDiscovered(baseCatalog)
        }
    }

    private static func readDiscovered() -> [CatalogAsset] {
        guard let data = try? Data(contentsOf: AppPaths.discoveredModels) else { return [] }
        return (try? JSONDecoder().decode([CatalogAsset].self, from: data)) ?? []
    }

    /// Written atomically: a failed write never leaves a truncated list.
    private static func writeDiscovered(_ list: [CatalogAsset]) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        try? data.write(to: AppPaths.discoveredModels, options: .atomic)
    }

    private static func withDiscovered(_ base: Catalog) -> Catalog {
        var c = base
        let extra = readDiscovered().filter { d in !base.models.contains { $0.filename == d.filename } }
        c.models += extra
        return c
    }

    // MARK: Boar Avatars

    /// What the vault reads from the app's files (android `BoarServices.checkVault`): installed knowledge packs (the
    /// catalog's and other `.sqlite` files in corpus/) and models added from Hugging Face. File checks: call it off the
    /// main actor.
    func vaultReadings() -> (packs: Int, hfModels: Int) {
        let fm = FileManager.default
        let catalogFiles = catalog.corpusCatalog.map { filesDir.appending(path: $0.filename).standardizedFileURL }
        let installed = catalog.corpusCatalog.filter {
            $0.format == "sqlite-pack" && fm.fileExists(atPath: filesDir.appending(path: $0.filename).path(percentEncoded: false))
        }.count
        let corpus = (try? fm.contentsOfDirectory(at: filesDir.appending(path: "corpus"), includingPropertiesForKeys: nil)) ?? []
        // An edition of a catalog pack (its older file until the update is in) is that pack, not an imported one.
        let local = corpus.filter { f in
            f.pathExtension == "sqlite" && !catalogFiles.contains(f.standardizedFileURL)
                && !catalog.corpusCatalog.contains { PackEdition.sameEdition($0.id, f.lastPathComponent) }
        }.count
        return (installed + local, discovered().count)
    }

    // MARK: installed models

    func fileOf(_ asset: CatalogAsset) -> URL { filesDir.appending(path: asset.filename) }

    func isPresent(_ asset: CatalogAsset) -> Bool {
        FileManager.default.fileExists(atPath: fileOf(asset).path(percentEncoded: false))
    }

    /// On the device and whole: a download in progress (or stopped half way: the resume keeps its partial file) isn't an
    /// installed answer model (android `isInstalled`, `StartLoad.complete`).
    func isInstalled(_ asset: CatalogAsset) -> Bool {
        guard asset.kind == .llm else { return isPresent(asset) }
        let size = (try? FileManager.default.attributesOfItem(atPath: fileOf(asset).path(percentEncoded: false))[.size] as? Int64) ?? nil
        return StartLoad.complete(isFile: size != nil, lengthBytes: size ?? 0, expectedBytes: asset.sizeBytes)
    }

    func installed(_ kind: AssetKind) -> [CatalogAsset] { catalog.models.filter { $0.kind == kind && isInstalled($0) } }

    /// The user's model, else the first installed one (the catalog's order puts the default first).
    func activeModel() -> CatalogAsset? {
        if let id = settings.activeModelId("llm"), let m = catalog.byId(id), isInstalled(m) { return m }
        return installed(.llm).first
    }

    /// The model the chat answers with: the active one, unless its load killed the app (CR-2). Then the model loaded
    /// before it, else the smallest installed one that isn't blocked.
    func answerModel() -> CatalogAsset? {
        guard let m = activeModel() else { return nil }
        let llms = installed(.llm)
        let pick = StartLoad.answering(active: startModel(m), installed: llms.map(startModel), isBlocked: loadGuard.isBlocked,
                                       lastLoadedId: settings.lastLoadedModelId)
        return pick.flatMap { p in p.id == m.id ? m : llms.first { $0.id == p.id } }
    }

    private func startModel(_ a: CatalogAsset) -> StartLoad.Model { StartLoad.Model(id: a.id, sizeBytes: a.sizeBytes) }

    /// What the chat may load on its own now (StartLoad): a blocked model never, a RED one only after "Load anyway".
    /// Apple's model and the Mac on the network take no memory of the GGUF's, so they always load.
    func startDecision() -> StartLoad.Decision {
        if backend != .llama, let m = activeModel() { return .load(modelId: m.id) }
        return StartLoad.decide(active: activeModel().map(startModel), installed: installed(.llm).map(startModel),
                                isBlocked: loadGuard.isBlocked, lastLoadedId: settings.lastLoadedModelId,
                                totalRamBytes: totalRamBytes, loadAnyway: Set(settings.loadAnywayIds))
    }

    func isRisky(_ a: CatalogAsset) -> Bool { StartLoad.risky(startModel(a), totalRamBytes: totalRamBytes) }

    /// "Load anyway": this model loads at start from now on without asking.
    func rememberLoadAnyway(_ modelId: String) {
        if !settings.loadAnywayIds.contains(modelId) { settings.loadAnywayIds.append(modelId) }
    }

    /// Everything BOAR keeps on the phone: models, packs, the knowledge base with imported documents, chats, settings.
    func storageUsedBytes() -> Int64 {
        var total: Int64 = 0
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]
        guard let e = FileManager.default.enumerator(at: filesDir, includingPropertiesForKeys: Array(keys)) else { return 0 }
        for case let url as URL in e {
            guard let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            // Allocated size first: a sparse or compressed file takes less than its length (what iOS Settings counts).
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
        }
        return total
    }

    // MARK: model backend (iOS only)

    /// Which engine answers: llama.cpp with a downloaded GGUF (default), or Apple's on-device model when the phone has it.
    var backend: ModelBackend {
        get { settings.jsonValue(forKey: ModelBackend.settingsKey)?.stringValue.flatMap(ModelBackend.init(rawValue:)) ?? .llama }
        set { settings.setJSONValue(newValue == .llama ? nil : .string(newValue.rawValue), forKey: ModelBackend.settingsKey) }
    }

    /// The session the default path answers with: Apple's model when chosen and available, the Mac on the network when
    /// chosen (nil while it can't be reached, so the answer says why), else the active GGUF loaded through the host; nil
    /// when no model is installed or it fails to load.
    func activeSession() async -> (any TextModelSession)? {
        if backend == .apple, let apple = await host.loadApple() { return apple }
        if backend == .remote {
            guard let server = RemoteConfig.server(settings) else { return nil }
            return await host.loadRemote(server)
        }
        guard let m = answerModel() else { return nil }
        return await host.loadSession(m.id)
    }

    private let boarSync = BoarSyncLock()

    /// BOAR's own passages (the guide and the FAQ, every language, BoarPack) in the index, as this build ships them
    /// (android syncBoarPack): removed when gone or changed, embedded when new. Nothing to embed after the first start of a
    /// build. Returns how many it embedded; 0 when the search model isn't installed yet (setup calls it again after its
    /// index). One at a time.
    func syncBoarPack() async -> Int {
        await boarSync.acquire()
        let n = await syncBoarPackLocked()
        await boarSync.release()
        return n
    }

    private func syncBoarPackLocked() async -> Int {
        do {
            var guides: [String: String] = [:]
            // Every guide the bundle ships for this edition, as Android lists its assets: a new language is just a new file.
            // The full app reads boar-guide-<lang>.md and boar-faq.json; BOAR Simple its own boar-simple-guide-<lang>.md and
            // boar-simple-faq.json, written for what it has. The ids carry a hash of the text, so the sync below swaps a
            // previous edition's passages for these.
            let guidePrefix = Edition.isSimple ? "boar-simple-guide-" : "boar-guide-"
            for url in Bundle.main.urls(forResourcesWithExtension: "md", subdirectory: nil) ?? [] {
                let name = url.deletingPathExtension().lastPathComponent
                guard name.hasPrefix(guidePrefix) else { continue }
                guides[String(name.dropFirst(guidePrefix.count))] = try String(contentsOf: url, encoding: .utf8)
            }
            let faq = AppPaths.bundled(Edition.isSimple ? "boar-simple-faq" : "boar-faq", ext: "json").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            let catalog = catalog, embedder = embedder
            return try await knowledgeBase.syncBoar(try BoarPack.passages(guides: guides, faqJson: faq)) { try await embedder.embed($0, catalog: catalog) }
        } catch {
            return 0
        }
    }

    /// After a pack is downloaded or removed: the next search opens the current set, which is opened and warmed now.
    func reloadPacks() {
        packs.reload()
        warmUpSearch()
    }

    /// Prepares the search in the background (Retriever.warmUp): the Portuguese names' index, the knowledge base's
    /// embeddings and the packs' lead vectors, so the first question doesn't wait for them (android F3: 3.6 s of the first
    /// Portuguese search, most of the first English one's 2 s). When the app opens and after a pack is installed or removed.
    func warmUpSearch() {
        let retriever = retriever
        Task.detached(priority: .utility) {
            let t0 = ContinuousClock.now
            retriever.warmUp()
            Self.log.info("search warm-up \(Int((ContinuousClock.now - t0) / .milliseconds(1)), privacy: .public) ms")
        }
    }

    /// Runs blocking work (SQLite, file scans) off the main actor.
    func background<T: Sendable>(_ body: @escaping @Sendable (BoarServices) throws -> T) async throws -> T {
        try await Task.detached(priority: .userInitiated) { try body(self) }.value
    }
}

/// The engine that answers. Stored in settings under `iosModelBackend` (not a Kotlin key).
enum ModelBackend: String, Sendable, CaseIterable, Identifiable {
    case llama
    case apple
    /// llama-server on another computer in the same network (a Mac mini); search and chats stay on this device.
    case remote
    static let settingsKey = "iosModelBackend"
    var id: String { rawValue }
}

/// The installed knowledge packs, opened on first search (catalog packs first, then other `.sqlite` files by name).
final class PackRegistry: @unchecked Sendable {
    private let filesDir: URL
    private let embeddingSha: String
    private let lock = OSAllocatedUnfairLock<[OpenPack]?>(initialState: nil)
    private static let log = BoarLog.logger("packs")

    init(filesDir: URL, embeddingSha: String) {
        self.filesDir = filesDir
        self.embeddingSha = embeddingSha
    }

    func open(catalog: Catalog) -> [OpenPack] {
        if let p = lock.withLock({ $0 }) { return p }
        let scanned = scan(catalog)
        return lock.withLock { current in
            if let existing = current {
                for p in scanned { Self.close(p) }
                return existing
            }
            current = scanned
            return scanned
        }
    }

    /// After a pack is downloaded or removed: the next search opens the current set.
    func reload() {
        let old = lock.withLock { current -> [OpenPack] in
            defer { current = nil }
            return current ?? []
        }
        for p in old { Self.close(p) }
    }

    private static func close(_ p: OpenPack) {
        switch p {
        case .format1(_, let db): db.close()
        case .format2(_, let pack): pack.close()
        }
    }

    private func scan(_ catalog: Catalog) -> [OpenPack] {
        let fm = FileManager.default
        // A pack's own file, else its older edition until the new one is in (adam, Dec 7); an edition of a catalog pack is never
        // read as an imported pack besides.
        let store = AssetStore(filesDir: filesDir, catalog: catalog)
        let packs = catalog.corpusCatalog.filter { $0.format == "sqlite-pack" }
        let catalogFiles = packs.map { ($0.id, store.usableFile($0) ?? filesDir.appending(path: $0.filename)) }
        let corpusDir = filesDir.appending(path: "corpus")
        let local = ((try? fm.contentsOfDirectory(at: corpusDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "sqlite" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .filter { f in !catalogFiles.contains { $0.1.standardizedFileURL == f.standardizedFileURL } }
            .filter { f in !packs.contains { PackEdition.sameEdition($0.id, f.lastPathComponent) } }
            .map { ("local-\($0.deletingPathExtension().lastPathComponent)", $0) }
        return (catalogFiles + local).compactMap { id, url -> OpenPack? in
            guard fm.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
            do {
                // Writable: a format-2 pack keeps its query vocabulary in temp tables on this connection.
                let db = try SqliteDatabase(path: url.path(percentEncoded: false))
                let meta = Dictionary(try db.query("SELECT key, value FROM meta") { ($0.string(0) ?? "", $0.string(1) ?? "") }, uniquingKeysWith: { $1 })
                switch Packs.packFormat(meta, embeddingSha256: embeddingSha) {
                case 1: return .format1(id, db)
                case 2: return .format2(id, try WikiPack.open(db: db, zstd: ZstdDecoder()))
                default:
                    db.close()
                    return nil
                }
            } catch {
                Self.log.error("pack \(id, privacy: .public) not opened: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
    }
}

/// The embedding model, loaded on first use; an empty vector when none is installed (keyword search only).
actor EmbedderHost {
    private let filesDir: URL
    private var session: LlamaSession?

    init(filesDir: URL) { self.filesDir = filesDir }

    func embed(_ text: String, catalog: Catalog) async throws -> [Float] {
        if session == nil {
            guard let asset = catalog.models.first(where: { $0.kind == .embedding && FileManager.default.fileExists(atPath: filesDir.appending(path: $0.filename).path(percentEncoded: false)) })
            else { return [] }
            let mark = BoarPerf.begin("embedder.load", asset.id)
            defer { mark.end() }
            session = try await LlamaSession.load(path: filesDir.appending(path: asset.filename).path(percentEncoded: false), params: EngineParams.embedder)
        }
        return try await session?.embed(text) ?? []
    }

    func unload() async {
        await session?.close()
        session = nil
    }
}

/// Portuguese article names for PT questions (pt-en.json in the app bundle), parsed on first use.
final class LexiconStore: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<PtLexicon.Lexicon?>(initialState: nil)

    var lexicon: PtLexicon.Lexicon {
        if let l = lock.withLock({ $0 }) { return l }
        let parsed: PtLexicon.Lexicon
        if let url = AppPaths.bundled("pt-en", ext: "json"), let data = try? Data(contentsOf: url), let l = try? PtLexicon.Lexicon(jsonData: data) {
            parsed = l
        } else {
            parsed = PtLexicon.Lexicon([:])
        }
        return lock.withLock { current in
            if let c = current { return c }
            current = parsed
            return parsed
        }
    }
}

/// A mutex held across awaits (android's Mutex): BOAR's pack syncs one at a time.
actor BoarSyncLock {
    private var held = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        if !held { held = true; return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func release() {
        if waiting.isEmpty { held = false } else { waiting.removeFirst().resume() }
    }
}

/// The chat's stop-all, reachable from the screens that unload the model (android `BoarServices.stopAnswersAndWait`). The
/// chat registers itself; with none open there is nothing to stop.
final class AnswerStopper: Sendable {
    private let hook = Mutex<(@MainActor @Sendable () async -> Bool)?>(nil)

    func register(_ stop: @escaping @MainActor @Sendable () async -> Bool) {
        hook.withLock { $0 = stop }
    }

    /// Stops every answer, title and summary and the questions waiting behind them, and waits for them to end (up to
    /// 15 s); false when something still uses the model.
    @MainActor
    func stopAndWait() async -> Bool {
        let stop = hook.withLock { $0 }
        return await stop?() ?? true
    }
}
