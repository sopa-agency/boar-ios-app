import BoarAnswer
import BoarCore
import BoarModels
import SwiftUI

/// The chat (ChatScreen.tsx / ChatHeader.tsx): what BOAR is doing (or the model) under the title, the empty state with
/// suggestions, the streaming conversation, and the composer.
struct ChatView: View {
    @Environment(AppModel.self) private var model
    @Bindable var chat: ChatController

    @State private var input = ""
    @State private var showingTones = false
    @State private var openSource: ChatSource?
    /// The header's mascot shown full screen.
    @State private var showingMascot = false
    /// The connection sheet (a tap on the header's connection word): the connection, the answer models, the catalog.
    @State private var showingConnection = false
    #if os(macOS)
    /// The Mac shows sources in a trailing inspector beside the answer instead of a sheet.
    @State private var showingSources = false
    @State private var inspectedSource: ChatSource?
    #endif
    @State private var voice = VoiceInputController()
    @FocusState private var composerFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.palette) private var palette

    /// The mic shows when voice input is on in Settings and this iPhone has the on-device transcriber.
    private var voiceOn: Bool { chat.services.settings.voiceInputEnabled && VoiceInputController.supported }

    /// The model answering and where it runs (the steps card under the question shows what an answer is doing).
    private var subtitle: String {
        if chat.loadingModel { return String(localized: "Loading the model…") }
        guard let name = chat.modelName, !chat.noModel else { return String(localized: "No answer model") }
        // One source (android HeaderModel): while adaptive routing has another model write the answer, "→ that model".
        // iOS adds where it runs (Android has only the phone).
        return HeaderModel.label(answeringNow: chat.isAnswering, answeringModel: chat.answeringModel, phoneModel: "\(name) · \(chat.modelPlace)")
            ?? name
    }

    /// The open chat's title; a new chat is just BOAR (none in BOAR Simple, where the home screen already says BOAR big).
    private var title: String {
        guard !chat.messages.isEmpty, let id = chat.sessionId,
              let session = model.sessions.first(where: { $0.id == id }), !session.title.isEmpty else {
            return Edition.isSimple && chat.messages.isEmpty ? "" : "BOAR"
        }
        return session.title
    }

    var body: some View {
        Group {
            if chat.messages.isEmpty {
                ChatEmptyState(noModel: chat.noModel, typing: composerFocused, chat: chat, onAsk: send, onFill: fill,
                               onDismissKeyboard: { composerFocused = false })
            } else {
                ChatConversation(chat: chat, onReuse: reuse, onOpenSource: open,
                                 typing: !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, onAsk: send, onFill: fill)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Android's chat background (bgTerminal), under the bars too.
        .background(Color(palette.bgTerminal).ignoresSafeArea())
        .alert("Delete your oldest chat?", isPresented: Binding(get: { chat.pruneNote != nil }, set: { if !$0 { chat.pruneCancel() } }),
               presenting: chat.pruneNote) { _ in
            Button("Keep All Chats") { chat.pruneKeepAll() }
            Button("Delete It", role: .destructive) { chat.pruneDelete() }
            Button("Cancel", role: .cancel) {}
        } message: { n in
            Text(PruneText.of(Self.pruneMessage(n), Labs.prunePluginsLine, pluginsOn: true))
        }
        .bottomBar {
            VStack(spacing: 0) {
                if !chat.queued.isEmpty { QueueStrip(chat: chat) }
                Composer(text: $input, focused: $composerFocused, toneSymbol: chat.currentTone.symbol, toneLabel: chat.currentTone.label,
                         deepResearch: chat.deepResearch, answering: chat.holdsModel, stopping: chat.stopping,
                         onSend: sendInput, onStop: chat.stop, onTones: showTones, voice: voiceOn ? voice : nil,
                         // The open mic: each pause sends, to the queue while BOAR answers; the keyboard stays as it is.
                         onVoiceSend: voiceSend, chat: chat)
            }
        }
        // Setup still running under the chat after a failed download: its banner, under the header.
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.setupPending, let setup = model.setup {
                SetupPendingBanner(flow: setup, onOpen: model.showSetupDetails)
            }
        }
        .navigationTitle(Text(verbatim: title))
        #if os(macOS)
        .navigationSubtitleIfAvailable(Text(subtitle))
        #endif
        .inlineNavigationTitle()
        .toolbar {
            // One plugins icon (android `HeaderBadges`, t9 Nov 10): shown in every profile while a plugin is on or listed as
            // off; a tap lists the last three used.
            if Labs.shared.headerIconShown {
                ToolbarItem(placement: .primaryAction) {
                    Button("Plugins on", icon: Symbols.labs) { model.pluginsListShown = true }
                }
            }
            #if os(macOS)
            // New Chat sits at the top of the sidebar (⌘N); the chat's own toolbar holds the sources inspector.
            ToolbarItem(placement: .primaryAction) {
                Toggle(isOn: $showingSources) {
                    Label("Sources", systemImage: "sidebar.trailing")
                }
                .help(showingSources ? "Hide Sources" : "Show Sources")
            }
            #else
            // BOAR's mascot beside the title, as Android's header has it; a tap shows it big (ChatHeader). BOAR Simple keeps
            // just the title: no model name, connection or speed.
            if !Edition.isSimple {
            ToolbarItem(placement: .principal) {
                ChatTitle(title: title, subtitle: subtitle, online: model.connectivity.online,
                          onMascot: { showingMascot = true }, onConnection: { showingConnection = true },
                          liveSpeed: chat.liveSpeed && chat.activity == .generating ? (chat.liveTokPerSec ?? 0) : nil)
            }
            }
            ChatToolbar(chat: chat, onNewChat: model.newChat)
            #endif
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showingMascot) {
            MascotFullView { showingMascot = false }
        }
        #endif
        .sheet(isPresented: $showingTones) { ToneSheet(chat: chat) }
        .sheet(isPresented: $showingConnection) {
            ConnectionSheet(online: model.connectivity.online, busy: chat.isAnswering, models: model.models,
                            onCatalog: openCatalog, onClose: { showingConnection = false })
        }
        // In the model, not here: a row closes it and its page opens once it's gone (`openPluginFromList`).
        .sheet(isPresented: Binding(get: { model.pluginsListShown }, set: { model.pluginsListShown = $0 }),
               onDismiss: { model.pluginsListDismissed() }) { PluginsSheet() }
        #if os(macOS)
        .inspector(isPresented: $showingSources) {
            SourceInspector(sources: inspectedSources, selected: $inspectedSource, technicalDetails: chat.technicalDetails)
                .inspectorColumnWidth(min: 260, ideal: 300, max: 520)
        }
        .onChange(of: openSource) { _, source in
            guard let source else { return }
            inspectedSource = source
            showingSources = true
            openSource = nil
        }
        .onChange(of: chat.sessionId) { inspectedSource = nil }
        .onChange(of: model.citationRequest) { _, url in
            guard let url else { return }
            model.citationRequest = nil
            openCitation(url)
        }
        #else
        .sheet(item: $openSource) { source in
            SourceSheet(source: source, technicalDetails: chat.technicalDetails)
        }
        #endif
        .debugChatSheets(source: $openSource, tones: $showingTones, chat: chat)
        .overlay(alignment: .top) { ToastView(message: $chat.toast) }
        // The connection sheet's model switch says how it went here, not later in Models (android: one toast for the app).
        .onChange(of: model.models?.toast) { _, message in
            guard let message, let models = model.models else { return }
            chat.toast = message
            models.toast = nil
        }
        // Haptic feedback (Settings → Display): a tap on send, a success when the answer is done.
        .sensoryFeedback(.impact(weight: .light), trigger: chat.messages.count) { old, new in
            new > old && chat.services.settings.hapticsEnabled
        }
        .sensoryFeedback(.success, trigger: chat.isAnswering) { was, now in
            was && !now && chat.services.settings.hapticsEnabled
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { voice.cancel() }
        }
        // Leaving the chat (Settings, Models… from the sidebar) or turning voice input off closes the mic: nothing keeps
        // listening and sending with no button to stop it (review of #86; android PromptBar's onDispose stops it).
        .onDisappear { voice.cancel() }
        .onChange(of: voiceOn) { _, on in
            if !on { voice.cancel() }
        }
        .onAppear {
            // A new chat opens ready to type, as Messages and ChatGPT do.
            focusIfEmpty()
            // Boar Avatars: voice input used (android VoiceInput).
            let vault = chat.services.vault
            voice.onRecognized = { vault.record { $0.voice = true } }
            voice.languageId = { [settings = chat.services.settings] in settings.languageId }
        }
        .onChange(of: chat.messages.isEmpty) { _, empty in
            // A question the memory note held is sent by the chat itself once its model loads: the answer gets the
            // screen, as after `send`.
            if empty { focusIfEmpty() } else { composerFocused = false }
        }
        // A memory note that comes in once the chat is open (the start load decides after `onAppear`) closes the keyboard,
        // which would push its title and message under the header. Dismissed without loading anything (OK), the field
        // is ready again; "Load Anyway" or "Try Again" starts a load, which may send a held question.
        .onChange(of: showsMemoryNote) { _, shown in
            if shown { composerFocused = false } else if !chat.loadingModel { focusIfEmpty() }
        }
        // Setup's first question waits in the field; the user sends it.
        .onChange(of: chat.prefill, initial: true) { _, q in
            guard let q else { return }
            fill(q)
            chat.prefill = nil
        }
    }

    #if os(macOS)
    /// `boar-source://<n>/<answer id>`: source n of that answer (of the latest answer when the id is missing).
    private func openCitation(_ url: URL) {
        guard let n = Int(url.host() ?? ""), n >= 1 else { return }
        let id = url.path().split(separator: "/").first.map(String.init)?.removingPercentEncoding
        let answer = chat.messages.last { $0.id == id } ?? chat.messages.last { !$0.isUser && !$0.sources.isEmpty }
        guard let answer, n <= answer.sources.count else { return }
        open(answer.sources[n - 1])
    }

    /// The sources of the answer the inspected source belongs to; with none picked, the latest answer's sources.
    private var inspectedSources: [ChatSource] {
        if let picked = inspectedSource, let owner = chat.messages.last(where: { $0.sources.contains(picked) }) {
            return owner.sources
        }
        return chat.messages.last(where: { !$0.isUser && !$0.sources.isEmpty })?.sources ?? []
    }
    #endif

    /// "You keep 10 chats, so starting this one deletes “A” and 2 more."
    private static func pruneMessage(_ n: PruneNote) -> String {
        if n.more > 0 {
            return String(localized: "You keep \(n.max) chats, so starting this one deletes “\(n.title)” and \(n.more) more.")
        }
        return String(localized: "You keep \(n.max) chats, so starting this one deletes “\(n.title)”.")
    }

    /// The "May Not Fit" or "Not Enough Memory" note sits on the empty chat (LoadCrashNotice).
    private var showsMemoryNote: Bool { chat.riskyLoad != nil || chat.loadCrash != nil }

    /// Not while a memory note is up: the keyboard would push the note's title and message out of sight, leaving only
    /// its buttons (iPhone test, Nov 16). Android doesn't focus the field at all.
    private func focusIfEmpty() {
        guard chat.messages.isEmpty, !chat.noModel, !showsMemoryNote else { return }
        composerFocused = true
    }

    /// The connection sheet's "Open the Model Catalog".
    private func openCatalog() {
        showingConnection = false
        model.selection = .screen(.models)
    }

    private func showTones() {
        showingTones = true
    }

    private func open(_ source: ChatSource) {
        openSource = source
    }

    private func fill(_ text: String) {
        input = text
        composerFocused = true
    }

    private func reuse(_ text: String) {
        fill(text)
        chat.toast = String(localized: "Question copied to the input")
    }

    /// The open mic: each pause sends; while setup is pending the words wait in the box like a typed question.
    private func voiceSend(_ text: String) {
        if model.setupPending {
            input = text
            chat.toast = String(localized: "BOAR answers once setup finishes.")
        } else {
            chat.send(text)
        }
    }

    private func sendInput() {
        send(input)
    }

    private func send(_ text: String) {
        // While BOAR answers the question waits its turn (the queue); the chat decides.
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        // The open mic goes on listening on the empty field; plain dictation ends.
        voice.fieldSent()
        // Not answered yet (setup is still running): the question goes back in the box.
        if model.setupPending {
            input = text
            chat.toast = String(localized: "BOAR answers once setup finishes.")
            return
        }
        chat.send(text)
        input = ""
        // The answer gets the whole screen: the keyboard closes on send.
        composerFocused = false
    }
}
