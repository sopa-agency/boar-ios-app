import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

/// Settings (android SettingsScreen.kt, ModelSetupScreen.tsx's sections) in the agreed order: how BOAR answers, what it
/// knows, memory, how it looks, who can open it, voice, then the technical corner and recovery.
///
/// Not ported: Android's text size (Dynamic Type replaces it) and the language picker (this build is English only).
struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    @State private var bridge: SettingsBridge

    init(services: BoarServices) {
        self.services = services
        _bridge = State(initialValue: SettingsBridge(settings: services.settings))
    }

    var body: some View {
        Form {
            ToneSection(services: services, bridge: bridge)
            ModelsSection(services: services)
            KnowledgeSection(services: services)
            MemorySection(services: services, bridge: bridge)
            DisplaySection(bridge: bridge)
            if let lock = model.lock { SecuritySection(lock: lock) }
            VoiceSection(bridge: bridge)
            Section {
                Toggle(isOn: bridge.binding({ $0.showLiveStats }, { $0.showLiveStats = $1 })) {
                    Text("Show Technical Details")
                    Text("Under each answer, tap the time and speed for the details (time to the first word, context, model); live speed while BOAR answers; hardware telemetry below.")
                }
                NavigationLink {
                    EngineTweaksScreen(services: services, bridge: bridge)
                } label: {
                    LabeledContent("Advanced Tweaks", value: bridge.read { $0.engineTweaks.isAuto } ? String(localized: "Auto") : String(localized: "Custom"))
                }
            } header: {
                Text("Advanced")
            }
            if bridge.read({ $0.showLiveStats }) {
                TelemetrySection(services: services)
            }
            RecoverySection(services: services, bridge: bridge)
        }
        .navigationTitle(AppScreen.settings.title)
        .onDisappear {
            // The tone, Deep Research, technical details and model may have changed.
            Task { await model.chat?.refreshSettings() }
        }
    }
}

// MARK: - How BOAR answers

private struct ToneSection: View {
    let services: BoarServices
    let bridge: SettingsBridge

    var body: some View {
        let personalities = services.personalities
        let id = bridge.read { $0.personalityId } ?? personalities.defaultId
        let deep = bridge.read { $0.deepResearchMode }
        Section {
            Picker("Answer Style", selection: bridge.binding({ $0.personalityId ?? personalities.defaultId }, { $0.personalityId = $1 })) {
                ForEach(personalities.personalities, id: \.id) { p in
                    Text(verbatim: "\(p.icon) \(p.label)").tag(p.id)
                }
            }
            Text(verbatim: personalities.get(id).description)
                .font(BrandFont.caption)
                .foregroundStyle(.secondary)
            if id == "custom" {
                TextField("Write your own system prompt…", text: bridge.binding({ $0.customSystemPrompt ?? "" }, { $0.customSystemPrompt = $1 }), axis: .vertical)
                    .lineLimit(3...8)
            }
            Picker(selection: bridge.binding({ $0.maxTokensChoice }, { $0.maxTokensChoice = $1 })) {
                Text("Auto (\(AppSettings.autoMaxTokens(personalityId: id, deepResearch: deep)))").tag(Int?.none)
                ForEach(personalities.maxTokensOptions, id: \.self) { n in
                    Text(verbatim: "\(n)").tag(Optional(n))
                }
            } label: {
                Text("Max Output Tokens")
                Text("Caps how long one answer can be. Lower is faster and easier on the battery.")
            }
            Toggle(isOn: bridge.binding({ $0.deepResearchMode }, { $0.deepResearchMode = $1 })) {
                Text("Deep Research")
                Text("Breaks the question into sub-questions, researches each, then writes one answer. Several model calls in a row, so it's noticeably slower. Works with any answer style.")
            }
            Toggle(isOn: bridge.binding({ $0.adaptiveRoutingEnabled }, { $0.adaptiveRoutingEnabled = $1 })) {
                Text("Adaptive Routing")
                Text("Picks a model per question from the ones installed, and can check the answer against its sources.")
            }
        } header: {
            Text("How BOAR Answers")
        }
    }
}

// MARK: - What BOAR knows

private struct ModelsSection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices

    var body: some View {
        let installed = services.installed(.llm)
        Section {
            LabeledContent("Answering With", value: model.chat?.modelLabel ?? "—")
            Picker("Answer Engine", selection: Binding(get: { model.backend }, set: { b in Task { await model.setBackend(b) } })) {
                Text("Downloaded Model (llama.cpp)").tag(ModelBackend.llama)
                Text("Apple On-Device Model").tag(ModelBackend.apple)
                    .selectionDisabled(!model.appleModelAvailability.isAvailable)
            }
            LabeledContent("Installed Models", value: installed.isEmpty ? "—" : installed.map(\.shortName).joined(separator: ", "))
            if let emb = services.catalog.models.first(where: { $0.kind == .embedding }) {
                if services.isPresent(emb) {
                    Label("Search model: \(emb.shortName)", systemImage: "checkmark.circle")
                        .font(BrandFont.caption)
                } else {
                    Label("Search model \(emb.shortName) isn't on this iPhone. Run setup again from Recovery.", systemImage: "exclamationmark.triangle")
                        .font(BrandFont.caption)
                        .foregroundStyle(.orange)
                }
            }
            Button("Open the Model Catalog", systemImage: AppScreen.models.symbol) { model.selection = .screen(.models) }
        } header: {
            Text("Models")
        } footer: {
            if !model.appleModelAvailability.isAvailable {
                Text(model.appleModelAvailability.userMessage)
            }
        }
    }
}

private struct KnowledgeSection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    @State private var collections = 0

    var body: some View {
        let packs = services.catalog.corpusCatalog.filter(services.isPresent)
        Section {
            Text(packs.isEmpty ? String(localized: "No knowledge packs yet: the built-in library only.")
                 : String(localized: "Knowledge packs on this iPhone: \(packs.map(\.shortName).joined(separator: ", "))"))
                .font(BrandFont.caption)
            LabeledContent("Your Documents", value: String(localized: "\(collections) collections"))
            Button("Open Documents and Packs", systemImage: AppScreen.documents.symbol) { model.selection = .screen(.documents) }
        } header: {
            Text("Offline Knowledge Base")
        }
        .task { collections = (try? await services.background { try $0.knowledgeBase.collections().count }) ?? 0 }
    }
}

// MARK: - Memory

private struct MemorySection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    let bridge: SettingsBridge
    @State private var confirmClear = false
    @State private var cleared = false

    var body: some View {
        Section {
            Toggle(isOn: bridge.binding({ $0.autoSummarize }, { $0.autoSummarize = $1 })) {
                Text("Summarize Older Turns")
                Text("Condenses older turns so long chats keep their context.")
            }
            Toggle(isOn: bridge.binding({ $0.autoGenerateTitles }, { $0.autoGenerateTitles = $1 })) {
                Text("Generate Chat Titles")
                Text("Names new chats from your first message.")
            }
            Picker("Recent Turns Before Summarizing", selection: bridge.binding({ $0.historyTurnThreshold }, { $0.historyTurnThreshold = $1 })) {
                ForEach([4, 6, 8, 12], id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            Picker("Saved Chats to Keep", selection: bridge.binding({ $0.maxSavedSessions }, { $0.maxSavedSessions = $1 })) {
                ForEach([5, 10, 25, 50], id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            Button(cleared ? "Chat History Cleared" : "Clear All Chat History", role: .destructive) { confirmClear = true }
                .disabled(cleared || (model.chat?.isAnswering ?? false))
        } header: {
            Text("Memory & Context")
        }
        .confirmationDialog("Clear all chat history?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear All", role: .destructive) {
                Task {
                    _ = try? await services.background { try $0.chats.clearAll() }
                    cleared = true
                    model.reloadSessions()
                    await model.chat?.refreshSettings()
                }
            }
        } message: {
            Text("This permanently deletes every saved chat and message on this iPhone.")
        }
    }
}

// MARK: - Display

private struct DisplaySection: View {
    @Environment(AppModel.self) private var model
    let bridge: SettingsBridge

    var body: some View {
        Section {
            Picker("Theme", selection: Binding(get: { model.themeId }, set: { model.setTheme($0) })) {
                ForEach(BoarTheme.all) { theme in
                    Text(verbatim: "\(theme.icon) \(theme.name)").tag(theme.id)
                }
            }
            Toggle(isOn: bridge.binding({ $0.hapticsEnabled }, { $0.hapticsEnabled = $1 })) {
                Text("Haptic Feedback")
                Text("A tap when you send and when an answer finishes.")
            }
        } header: {
            Text("Display & Theme")
        } footer: {
            Text("Text size follows the iPhone's Dynamic Type setting.")
        }
    }
}

// MARK: - Security

private struct SecuritySection: View {
    let lock: AppLock

    var body: some View {
        Section {
            if lock.available || lock.enabled {
                Toggle(isOn: Binding(get: { lock.enabled }, set: { on in Task { if on { await lock.enable() } else { await lock.disable() } } })) {
                    Label("Lock with \(lock.methodName)", systemImage: lock.methodSymbol)
                }
                .disabled(lock.busy)
            } else {
                Label("Set a passcode for this iPhone in Settings to lock BOAR.", systemImage: "lock.slash")
                    .font(BrandFont.caption)
            }
            if let error = lock.error {
                Text(error)
                    .font(BrandFont.caption)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Security")
        } footer: {
            Text(lock.enabled
                 ? "On. Chats are stored encrypted; the key stays in this iPhone's Keychain and opens only after \(lock.methodName)."
                 : "Off. Anyone who can open this iPhone can read your chats in BOAR.")
        }
    }
}

// MARK: - Voice

private struct VoiceSection: View {
    let bridge: SettingsBridge
    @State private var state: VoiceTranscriber.AssetState?
    @State private var installing: Double?
    @State private var error: String?

    var body: some View {
        Section {
            Toggle(isOn: bridge.binding({ $0.voiceInputEnabled }, { $0.voiceInputEnabled = $1 })) {
                Text("Voice Input")
                Text("Shows the microphone in the chat to dictate questions.")
            }
            LabeledContent("Speech Engine") {
                switch state {
                case nil: ProgressView()
                case .installed?: Text("On device (English)")
                case .downloadable?: Text("Needs a one-time download")
                case .downloading?: Text("Downloading…")
                case .unsupported?: Text("Unavailable on this iPhone")
                }
            }
            if state == .downloadable || state == .downloading {
                if let installing {
                    ProgressView(value: installing) { Text("Downloading the English speech model…") }
                } else {
                    Button("Download the English Speech Model", systemImage: "arrow.down.circle") { install() }
                }
            }
            if let error {
                Text(error).font(BrandFont.caption).foregroundStyle(.red)
            }
        } header: {
            Text("Voice Input")
        } footer: {
            Text("Dictation runs with Apple's on-device speech recognizer: the audio never leaves this iPhone.")
        }
        .task { state = await VoiceTranscriber.assetState() }
    }

    private func install() {
        installing = 0
        error = nil
        Task {
            do {
                try await VoiceTranscriber.installAssets { p in Task { @MainActor in installing = p } }
            } catch {
                self.error = error.localizedDescription
            }
            installing = nil
            state = await VoiceTranscriber.assetState()
        }
    }
}

// MARK: - Recovery

private struct RecoverySection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    let bridge: SettingsBridge
    @State private var confirmReset = false
    @State private var confirmPurge = false
    @State private var purging = false

    var body: some View {
        Section {
            Button("Run Setup Again", systemImage: "arrow.counterclockwise") { model.reopenSetup() }
            Button("Reset Settings", systemImage: "slider.horizontal.2.gobackward") { confirmReset = true }
            Button(role: .destructive) {
                confirmPurge = true
            } label: {
                if purging {
                    ProgressView("Erasing…")
                } else {
                    Label("Erase All Data", systemImage: "trash")
                }
            }
            .disabled(purging || (model.chat?.isAnswering ?? false))
        } header: {
            Text("Recovery")
        } footer: {
            Text("Setup checks the models and library again. Reset Settings puts the theme, answer style, Deep Research, Advanced tweaks and display options back to their defaults; models, chats, documents and the lock stay. Erase All Data deletes every model, pack, document and chat on this iPhone.")
        }
        .confirmationDialog("Reset all settings?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                services.settings.resetPreferences()
                services.backend = .llama
                model.setTheme(BoarTheme.defaultId)
                bridge.touch()
                Task {
                    await services.host.unload()
                    await model.chat?.refreshSettings()
                    model.reopenSetup()
                }
            }
        } message: {
            Text("Settings go back to their defaults and setup opens again. Downloaded models and packs, your chats, documents, the lock and your custom prompt are kept.")
        }
        .confirmationDialog("Erase all data?", isPresented: $confirmPurge, titleVisibility: .visible) {
            Button("Erase All Data", role: .destructive) {
                purging = true
                Task {
                    await DataPurge.eraseAll(services: services, lock: model.lock)
                    purging = false
                    model.setTheme(BoarTheme.defaultId)
                    model.reloadSessions()
                    await model.chat?.refreshSettings()
                    model.reopenSetup()
                }
            }
        } message: {
            Text("This is immediate and can't be undone. Every downloaded model, knowledge pack, imported document, chat and summary is deleted; setup starts over.")
        }
    }
}
