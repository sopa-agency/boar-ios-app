import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// The screens reachable from the sidebar besides the chat (`DestinationScreen`).
enum AppScreen: String, Hashable, CaseIterable, Identifiable {
    case documents, models, settings, evaluation, about, labs
    var id: String { rawValue }

    /// The sidebar's Library rows. Settings is the sidebar's top-left button; About is inside Settings and the
    /// Evaluation in Models (its Models Evaluation card).
    static let sidebarCases: [AppScreen] = [.documents, .models]

    var title: String {
        switch self {
        case .documents: String(localized: "Knowledge")
        case .models: String(localized: "Models")
        case .settings: String(localized: "Settings")
        case .evaluation: String(localized: "Evaluation")
        case .about: String(localized: "About")
        case .labs: String(localized: "Plugins")
        }
    }

    var symbol: AppIcon {
        switch self {
        case .documents: Symbols.library
        case .models: Symbols.model
        case .settings: Symbols.settings
        case .evaluation: Symbols.benchmark
        case .about: "info.circle"
        case .labs: Symbols.labs
        }
    }
}

/// What the split view's sidebar has selected: the open chat (a saved session or a new one) or another screen.
enum SidebarItem: Hashable {
    case newChat
    case session(String)
    case screen(AppScreen)
}

/// A menu command (Mac) that the sidebar carries out: focus its search, or ask to rename or delete a chat.
enum SidebarRequest: Equatable {
    case find
    case rename(String)
    case delete(String)
}

/// The app's root state (iOS counterpart of android `BoarServices` + MainActivity's screen switch): opens the engine
/// services off the main actor, decides between setup and the chat, and owns the controllers the screens observe.
@MainActor
@Observable
final class AppModel {
    enum Phase {
        case launching
        case setup
        case ready
        case failed(String)
    }

    private(set) var phase: Phase = .launching
    private(set) var services: BoarServices?
    private(set) var chat: ChatController?
    private(set) var setup: SetupFlow?
    private(set) var sessions: [ChatSession] = []
    /// The catalog (downloads keep going on other screens), documents, evaluation and the app lock.
    private(set) var models: ModelsController?
    private(set) var documents: DocumentsController?
    private(set) var evaluation: EvaluationController?
    private(set) var lock: AppLock?
    @ObservationIgnored private let spotlight = SpotlightDonor()
    /// Settings → Free memory when I leave BOAR: the release waiting to happen while BOAR is in the background.
    @ObservationIgnored private var memoryRelease: Task<Void, Never>?
    @ObservationIgnored private var inForeground = true
    /// The sidebar's last selection, to see the Models screen being left (the vault counts packs and models then).
    @ObservationIgnored private var lastSelection: SidebarItem? = .newChat
    var selection: SidebarItem? = .newChat
    /// System or one of Android's themes (Settings → Display), as read from `themeId`. Only `setTheme` writes it back:
    /// reading never rewrites the stored id, so a theme that can't show here or an unset id stays as it was until
    /// someone picks a theme. Read from the settings' defaults when the app starts, before the services open, so the
    /// first frames are already in the chosen theme instead of System's.
    private var chosenTheme: ThemeChoice = AppModel.launchTheme()

    /// The theme on screen (and selected in the pickers): the chosen one, or Moonlight for a Boar Avatars theme while
    /// Boarverse is off (android MainActivity).
    var theme: ThemeChoice { chosenTheme.shown(boarverse: boarverse) }

    /// The theme pickers' choices (Settings → Display, setup): the open themes, and Boar Avatars' while Boarverse is
    /// on and they're unlocked.
    var themeChoices: [ThemeChoice] {
        let available = services.map { ThemeTokens.available(boarverse: boarverse, state: $0.vault.state) } ?? ThemeTokens.open
        return ThemeChoice.choices(current: theme, available: available)
    }

    /// Boarverse is on: the vault's switch once the services are open, the stored one before (the first frames).
    private var boarverse: Bool { services?.vault.enabled ?? Self.launchBoarverse }
    private static let launchBoarverse: Bool = {
        #if DEBUG
        if DebugLaunch.boarverse { return TruffleVault.available }
        #endif
        return TruffleVault.isOn(stored: AppPaths.defaults.object(forKey: TruffleVault.enabledKey) as? Bool)
    }()

    /// BOAR Simple offers System, Light and Dark: any other stored theme shows as System.
    static func simpleTheme(_ choice: ThemeChoice) -> ThemeChoice {
        guard Edition.isSimple else { return choice }
        return Edition.appearances.contains(choice) ? choice : .system
    }

    /// The theme picked in Settings → Display, saved under Android's id (or "system").
    func setTheme(_ choice: ThemeChoice) {
        chosenTheme = choice
        services?.settings.themeId = choice.storedId
        // Settings → Display and setup's theme page both come here (android SettingsScreen, SetupGuide).
        services?.vault.record { $0.themeChanged = true }
    }

    /// Settings were reset or erased: the theme goes back to System with nothing stored.
    func themeWasReset() {
        chosenTheme = .system
    }

    private static func launchTheme() -> ThemeChoice {
        #if DEBUG
        if let id = DebugLaunch.theme { return ThemeChoice(storedId: id) }
        // The demo's defaults still hold the last demo run here (start() resets them): System until then.
        if DebugLaunch.demo { return .system }
        #endif
        // The same store BoarServices opens (UserDefaults): one key, read synchronously.
        return simpleTheme(ThemeChoice(storedId: AppSettings(store: UserDefaultsKeyValueStore(defaults: AppPaths.defaults)).themeId))
    }

    let connectivity = Connectivity()
    /// Set by a menu command, cleared by the sidebar once it acts on it.
    var sidebarRequest: SidebarRequest?
    /// A citation link the system handed back (Mac): `boar-source://<n>/<answer id>`; the chat opens that source.
    var citationRequest: URL?
    /// The plugin whose page is open over whatever is on screen (a tap on an answer's plugin name).
    var pluginSheet: String?
    /// The chat header's plugins sheet (the icon beside New Chat).
    var pluginsListShown = false
    /// The plugin tapped in the plugins sheet, opened once that sheet is gone (one sheet at a time).
    @ObservationIgnored private var pluginAfterList: String?

    func openPlugin(_ id: String) {
        if Edition.isSimple { return }
        pluginSheet = id
    }

    /// A row of the plugins sheet (android `HeaderBadges`, `open = false; go("lab:id")`): the sheet closes and the
    /// plugin's page opens over the chat.
    func openPluginFromList(_ id: String) {
        if Edition.isSimple { return }
        pluginAfterList = id
        pluginsListShown = false
    }

    /// The plugins sheet finished closing: open the page tapped in it, if any.
    func pluginsListDismissed() {
        guard let id = pluginAfterList else { return }
        pluginAfterList = nil
        pluginSheet = id
    }

    /// A plugin page's Try row (android `AskFromPlugin`): a new chat that asks it, or one with it waiting in the box.
    /// Whichever sheet the page sits in closes, as Android's tap does.
    func askFromPlugin(_ question: String, send: Bool) {
        if Edition.isSimple { return }
        pluginSheet = nil
        pluginsListShown = false
        newChat()
        guard let chat else { return }
        if send { chat.send(question) } else { chat.prefill = question }
    }

    /// File → Import Documents… (Mac): the Documents screen opens its file picker.
    var importRequest = false
    /// Setup was opened from the app (Settings → Recovery): it offers the way back.
    private(set) var setupFromApp = false

    /// Opens the engine (SQLite, catalog, packs registry) on a background task, then shows setup or the chat.
    func start() async {
        guard services == nil else { return }
        BackgroundDownloads.shared.activate()
        PerfMonitor.start()
        #if DEBUG
        DemoFiles.reset()
        #if os(macOS)
        DebugSnapshot.scheduleIfRequested()
        #endif
        #endif
        do {
            let open = BoarPerf.begin("services.open")
            let services = try await Task.detached(priority: .userInitiated) { try BoarServices() }.value
            open.end()
            self.services = services
            services.vault.connectivity = connectivity
            // BOAR's guide and FAQ into the index (a no-op once this build's passages are there), then the search's warm-up:
            // BOAR's own passages change the knowledge base.
            Task.detached(priority: .utility) {
                _ = await services.syncBoarPack()
                services.warmUpSearch()
            }
            #if DEBUG
            await DemoSeed.run(services: services)
            if let remote = DebugLaunch.remote {
                services.backend = .remote
                RemoteConfig.setAddress(remote, services.settings)
            }
            #endif
            if Edition.isSimple {
                // One fixed way of answering: the default style, no Deep Research, no Personal Files style.
                services.settings.personalityId = nil
                services.settings.deepResearchMode = false
            }
            chosenTheme = Self.simpleTheme(ThemeChoice(storedId: services.settings.themeId))
            #if DEBUG
            // For this run only: -uiTheme doesn't touch the stored choice.
            if let id = DebugLaunch.theme { chosenTheme = ThemeChoice(storedId: id) }
            #endif
            let chat = ChatController(services: services)
            chat.onSessionsChanged = { [weak self] in self?.reloadSessions() }
            self.chat = chat
            wireFeatures(services, chat: chat)
            checkVault()
            // Setup is complete when everything required and an answer model are on disk (file checks, off the main actor).
            let complete = (try? await services.background { $0.assets.requiredPresent() }) ?? false
            let setup = SetupFlow(services: services)
            // Setup opened early (a download failed): the app opens on the chat, and setup goes on under it.
            if setup.openedEarlyAtStart || (complete && !setup.unfinished) {
                if setup.openedEarlyAtStart { self.setup = setup }
                phase = .ready
                // The demo's "installed" models are empty files: nothing may try to load them. The load starts 600 ms
                // after the chat appears, past its first render: on the iPhone 13 (2 performance cores) loading
                // alongside that render made a ~0.3 s launch microhang. A setup preview (`-uiScreen setup…`) loads
                // nothing either: ending that run mid-load would block the model as a load kill.
                if (!DebugLaunch.demo || services.backend == .remote) && !DebugLaunch.previewsSetup {
                    Task {
                        try? await Task.sleep(for: .milliseconds(600))
                        chat.preload()
                    }
                }
                reloadSessions()
                drainInbox()
            } else {
                self.setup = setup
                phase = .setup
            }
            #if DEBUG
            Task { await DebugRouter.apply(self) }
            #endif
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// The feature controllers and how they talk to the chat.
    private func wireFeatures(_ services: BoarServices, chat: ChatController) {
        let models = ModelsController(services: services)
        let evaluation = EvaluationController(services: services)
        models.onModelChanged = { [weak chat, weak evaluation] in
            chat?.refreshModel()
            evaluation?.reloadConfigs()
        }
        evaluation.chatBusy = { [weak chat] in chat?.isAnswering ?? false }
        let lock = AppLock(services: services)
        lock.onUnlocked = { [weak self] in
            guard let self else { return }
            self.reloadSessions()
            self.drainInbox()
        }
        // The chat's answer and its queue stop before a model is unloaded, removed or reconfigured, an evaluation starts or
        // chats are erased (android stopAnswersAndWait).
        services.answers.register { [weak chat] in await chat?.stopAllAndWait() ?? true }
        // Erasing after a lost key: answers stop first (up to 15 s) and the queue is dropped, then the chat on screen
        // starts over.
        lock.stopAnswers = { _ = await services.answers.stopAndWait() }
        lock.onErased = { [weak self] in
            guard let self else { return }
            self.newChat()
            Task { await self.documents?.refresh() }
        }
        self.models = models
        self.evaluation = evaluation
        self.documents = DocumentsController(services: services)
        self.lock = lock
        #if DEBUG
        // The bench harness drops device requests in Documents/eval/requests (debug builds, as on Android).
        evaluation.startPolling()
        // -uiGrantThemes YES (android BenchActivity's adb-only "themes" run): every Boar Avatars theme opened, to test them.
        if DebugLaunch.grantThemes { for theme in ThemeTokens.vault { services.vault.grantTheme(theme.id) } }
        #endif
    }

    // MARK: Siri, Shortcuts and Spotlight

    /// Runs what Siri or Spotlight asked for once BOAR is ready and unlocked: a question on a new chat, or a saved chat.
    func drainInbox() {
        guard case .ready = phase, let chat, lock?.locked != true else { return }
        let inbox = IntentInbox.shared
        if let id = inbox.sessionId, !chat.holdsModel {
            inbox.sessionId = nil
            selection = .session(id)
        }
        if let q = inbox.question, !chat.holdsModel {
            inbox.question = nil
            newChat()
            chat.send(q)
        }
    }

    // MARK: setup

    /// Setup ended ("Open BOAR"): the chat, with the model it installed.
    func finishSetup() {
        setup?.forget()
        setup = nil
        setupFromApp = false
        phase = .ready
        guard let chat else { return }
        Task {
            await chat.refreshSettings()
            chat.preload()
        }
        reloadSessions()
        drainInbox()
    }

    /// Setup is still running under the chat (opened after a failed download): the chat shows its banner and doesn't answer.
    var setupPending: Bool {
        if case .ready = phase { return setup?.pending == true }
        return false
    }

    /// "Open BOAR" while setup isn't finished (a download failed): the chat opens, setup keeps going under it.
    func openSetupEarly() {
        guard let setup else { return }
        setup.openEarly()
        setupFromApp = false
        phase = .ready
        reloadSessions()
    }

    /// The chat's banner: back to the download's details.
    func showSetupDetails() {
        guard let setup else { return }
        setup.showDetails(true)
        phase = .setup
    }

    /// Setup finished in the background under the chat: it ends there and the chat takes the model.
    func endEarlySetupIfFinished() {
        guard setupPending == false, let setup, setup.openedEarly, setup.finished, case .ready = phase else { return }
        finishSetup()
    }

    /// BOAR Simple's way out of "no answer model": the same one-screen download as Get Started (the recommended model and the
    /// Essentials library; what is already on the device is skipped), then the chat again. BOAR Simple has no Models screen.
    func downloadModelAgain() {
        guard Edition.isSimple else { return }
        reopenSetup()
        setup?.choosePackage(.essential)
        setup?.install()
    }

    /// Settings → Recovery: the wizard again; the chat stays one tap away.
    func reopenSetup() {
        guard let services else { return }
        let flow = setup ?? SetupFlow(services: services)
        flow.restart()
        setup = flow
        setupFromApp = true
        phase = .setup
    }

    // MARK: sessions sidebar

    func reloadSessions() {
        guard let services else { return }
        Task {
            let list = (try? await services.background { try $0.chats.listSessions() }) ?? []
            self.sessions = list
            // Spotlight gets the titles while the lock is off (sealed titles never reach the system index).
            let locked = self.lock?.enabled ?? false
            let spotlight = self.spotlight
            Task.detached(priority: .utility) { await spotlight.sync(list, locked: locked) }
            // A new chat got its session: highlight it without reopening it.
            if let open = self.chat?.sessionId, self.selection == .newChat { self.selection = .session(open) }
        }
    }

    /// The sidebar's selection changed: open that chat, or start a new one.
    func select(_ item: SidebarItem?) {
        // BOAR Simple has no Models, Knowledge, Evaluation or Plugins screens: a request for one stays on the chat.
        if case .screen(let screen)? = item, !Edition.allows(screen) {
            selection = .newChat
            return
        }
        // Leaving Models: packs and models from Hugging Face may have come or gone (android MainActivity, "models").
        if lastSelection == .screen(.models) && item != .screen(.models) { checkVault() }
        lastSelection = item
        guard let chat else { return }
        switch item {
        case .newChat: if chat.sessionId != nil { chat.newChat() }
        case .session(let id): chat.openSession(id)
        case .screen, .none: break
        }
        // Leaving Boar Labs covers the leaked teasers again; moving between its labs keeps them.
        if item != .screen(.labs) { Labs.shared.coverAll() }
    }

    func newChat() {
        chat?.newChat()
        selection = .newChat
    }

    /// After an import, "Ask about them": a new chat in the Personal Files style, which answers only from the files.
    func askAboutFiles() {
        documents?.imported = nil
        chat?.setTone("personal")
        newChat()
    }

    func deleteSession(_ id: String) async {
        await chat?.deleteSession(id)
        if selection == .session(id) { selection = .newChat }
        reloadSessions()
    }

    func renameSession(_ id: String, to title: String) async {
        await chat?.renameSession(id, to: title)
    }

    // MARK: model seam choice

    /// Apple's on-device model can answer on this phone (Apple Intelligence on, model ready).
    var appleModelAvailability: AppleModelAvailability { AppleModelAvailability.current }

    var backend: ModelBackend { services?.backend ?? .llama }

    /// The Settings picker: a new choice switches the backend.
    var backendChoice: ModelBackend {
        get { backend }
        set { Task { await setBackend(newValue) } }
    }

    /// Switches between llama.cpp (a downloaded GGUF) and Apple's on-device model; the next answer loads it.
    func setBackend(_ backend: ModelBackend) async {
        guard let services, services.backend != backend else { return }
        // The answer being written (and the queue) stop first: the queue must not go on with the other backend.
        _ = await services.answers.stopAndWait()
        services.backend = backend
        await services.host.unload()
        chat?.refreshModel()
        chat?.preload()
    }

    // MARK: lifecycle

    /// The open chat's id, when a saved chat is selected.
    var selectedSessionId: String? {
        if case .session(let id) = selection { id } else { nil }
    }

    /// The app went to the background: Metal work is not allowed there on iPhone, so a running answer stops (its text is
    /// kept). A Mac keeps answering behind other windows and while minimized.
    func didEnterBackground() {
        inForeground = false
        // A kill from now on is iOS reclaiming a background app, not the model's load (LoadGuard); also for a load still
        // in flight, which isn't resident yet (BOAR-36).
        services?.host.settleResident()
        services?.exits.enteredBackground()
        #if !os(macOS)
        chat?.stopForBackground()
        scheduleMemoryRelease()
        #endif
        lock?.lockOnBackground()
    }

    #if !os(macOS)
    /// Settings → Free memory when I leave BOAR (android `BoarServices.onBackground`): after the chosen delay (Auto: at
    /// once) the model is unloaded, so iOS doesn't end BOAR to get its memory back. A stopped answer, title or load is
    /// waited for; coming back first cancels it. The chat stays as it is and the next question loads the model again.
    /// iOS gives a backgrounded app about 30 s: a longer pick only takes effect if BOAR is still running then.
    private func scheduleMemoryRelease() {
        memoryRelease?.cancel()
        memoryRelease = nil
        guard let services, services.settings.freeMemoryInBackground else { return }
        let settings = services.settings
        let wait = FreeMemory.delayMs(settings.freeMemoryAfterMinutes)
        #if canImport(UIKit)
        // The grant ends exactly once: when the release is done, or when iOS says the background time is up. Without the
        // expiration handler a 5 or 30 min pick outlived the grant and the watchdog ended BOAR instead (PR #1 review).
        let grant = BackgroundGrant()
        grant.id = UIApplication.shared.beginBackgroundTask(withName: "BOAR free memory") { [weak self] in
            MainActor.assumeIsolated {
                self?.memoryRelease?.cancel()
                self?.memoryRelease = nil
                grant.end()
            }
        }
        #endif
        memoryRelease = Task { @MainActor [weak self] in
            #if canImport(UIKit)
            defer { grant.end() }
            #endif
            try? await Task.sleep(for: .milliseconds(wait))
            while !Task.isCancelled, let self {
                let busy = self.chat?.usesModel ?? false
                switch FreeMemory.decide(enabled: settings.freeMemoryInBackground, inForeground: self.inForeground,
                                         loaded: services.host.current != nil, busy: busy) {
                case .skip:
                    return
                case .wait:
                    try? await Task.sleep(for: .milliseconds(FreeMemory.busyPollMs))
                case .unload:
                    await services.host.unload()
                    BoarPerf.event("model.unloaded", "\(wait / 1000) s in the background")
                    return
                }
            }
        }
    }
    #endif

    /// Not active, still on screen or in the app switcher (where a swipe ends BOAR without a background step): LoadGuard
    /// excuses a load kill from here once (BOAR-36). A Mac app is inactive behind every other app's window, and ⌘Q already
    /// clears the marker, so this is iPhone-only.
    func didResignActive() {
        #if !os(macOS)
        services?.exits.resignedActive()
        #endif
    }

    func didBecomeActive() {
        inForeground = true
        services?.exits.becameActive()
        memoryRelease?.cancel()
        memoryRelease = nil
        setup?.onForeground()
        drainInbox()
        checkVault()
    }

    // MARK: Boar Avatars

    /// The vault's facts that come from the device and the app's files (android `BoarServices.checkVault`): at launch,
    /// whenever BOAR becomes active again, and after leaving Models.
    func checkVault() {
        guard let services else { return }
        let pinOn = lock?.enabled ?? false
        Task {
            guard let read = try? await services.background({ $0.vaultReadings() }) else { return }
            await services.vault.onOpen(pinOn: pinOn, packs: read.packs, hfModels: read.hfModels)
        }
    }
}

#if canImport(UIKit)
/// A background task identifier that ends once, whichever of the release or the expiration handler comes first.
@MainActor
private final class BackgroundGrant {
    var id: UIBackgroundTaskIdentifier = .invalid

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
#endif
