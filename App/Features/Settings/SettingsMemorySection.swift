import BoarAnswer
import BoarCore
import BoarRAG
import SwiftUI

/// Chats (android 2.1.0 `native.settings.chats`): what's about the chat while BOAR answers (haptics and the live speed since
/// Dec 3, Read more sources since Dec 6, on a phone that qualifies, and Creativity since Dec 8), titles, long chats' older
/// turns, how many saved chats to keep, and clearing them. How many recent turns stay word for word is a builder's row: Advanced (android: Device setup).
/// "Ask Before Deleting a Chat" stays on iOS (Android has Undo instead).
struct SettingsMemorySection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    let bridge: SettingsBridge
    /// A limit under the chats there are waits behind a dialog naming the oldest (android rc3 e2530996): the limit picked
    /// and the chats it would delete, oldest first.
    @State private var lowering: Lowering?

    private struct Lowering {
        let max: Int
        let going: [ChatSession]
    }

    /// Reads the saved limit; a pick that would delete chats is held, not written.
    private var limit: Binding<Int> {
        Binding(
            get: { bridge.read { $0.maxSavedSessions } },
            set: { pick($0) }
        )
    }

    private var readMoreShown: Bool { !Edition.isSimple && SearchArm.qualifies(totalRamBytes: services.totalRamBytes) }

    var body: some View {
        Section {
            // Haptics and the live speed are about the chat while BOAR answers: here, not in Display & Theme (adam, Dec 3).
            #if !os(macOS)
            Toggle(isOn: bridge.binding({ $0.hapticsEnabled }, { $0.hapticsEnabled = $1 })) {
                SettingsLabel("Haptics", symbol: "hand.tap.fill")
            }
            #endif
            Toggle(isOn: bridge.binding({ $0.showLiveSpeed }, { $0.showLiveSpeed = $1 })) {
                SettingsLabel("Show speed while answering", symbol: "speedometer")
            }
            // Read more sources (adam, 1 Dec): S1-1000 in the chat (`SearchArm`). Only on a phone that qualifies (12 GB); off by
            // default; Deep Research reads more there anyway. Here since Dec 6 (adam): no Answers section. Not in BOAR Simple.
            if readMoreShown {
                Toggle(isOn: bridge.binding({ $0.readMoreSources }, { $0.readMoreSources = $1 })) {
                    SettingsLabel("Read more sources", symbol: Symbols.sources)
                }
            }
            // Creativity (adam, Dec 8): the answers' temperature, Balanced by default (`AnswerTemperature`).
            Picker(selection: bridge.binding({ AnswerTemperature.Level.of($0.answerCreativity) }, { $0.answerCreativity = $1.id })) {
                Text("Precise").tag(AnswerTemperature.Level.precise)
                Text("Balanced").tag(AnswerTemperature.Level.balanced)
                Text("Creative").tag(AnswerTemperature.Level.creative)
            } label: {
                SettingsLabel("Creativity", symbol: "sparkles")
            }
            .pickerStyle(.menu)
            // The switches together, the choices under them (android ffaf3352).
            // Summaries first, then titles, as android 2.1.0's Chats.
            Toggle(isOn: bridge.binding({ $0.autoSummarize }, { $0.autoSummarize = $1 })) {
                SettingsLabel("Summarize Older Turns", symbol: "text.append")
            }
            Toggle(isOn: bridge.binding({ $0.autoGenerateTitles }, { $0.autoGenerateTitles = $1 })) {
                SettingsLabel("Generate Chat Titles", symbol: "character.cursor.ibeam")
            }
            Toggle(isOn: bridge.binding({ $0.confirmChatDelete }, { $0.confirmChatDelete = $1 })) {
                SettingsLabel("Ask Before Deleting a Chat", symbol: "trash.fill")
            }
            Picker(selection: limit) {
                Text("All Chats").tag(AppSettings.keepAllChats)
                ForEach([5, 10, 25, 50], id: \.self) { Text(verbatim: "\($0)").tag($0) }
            } label: {
                SettingsLabel("Chats to Keep", symbol: "tray.full.fill")
            }
            .pickerStyle(.menu)
            SettingsClearChatsRows(services: services)
        } header: {
            BoarHeader {
                Text("Chats")
            }
        } footer: {
            BoarFooter {
                Text("Tokens per second, at the top of the chat while BOAR writes.")
                if readMoreShown { Text("Reads more of the top articles, so the first word takes longer.") }
                Text("Higher gives more varied answers, and more made-up details.")
                Text("Long chats keep their context: older turns are condensed and the most recent ones stay word for word. New chats are named from your first message. BOAR keeps every chat unless you set a limit; then it asks before it deletes your oldest ones. Off, one tap deletes a chat.")
            }
        }
        .task {
            if let d = DebugLaunch.dialog, d.hasPrefix("lower-"), let n = Int(d.dropFirst(6)) {
                try? await Task.sleep(for: .seconds(1))
                pick(n)
            }
        }
        .alert("Delete your oldest chats?", isPresented: Binding(get: { lowering != nil }, set: { if !$0 { lowering = nil } }),
               presenting: lowering) { l in
            Button("Keep All Chats") {
                bridge.settings.maxSavedSessions = AppSettings.keepAllChats
                bridge.touch()
            }
            Button("Delete Them", role: .destructive) { deleteNow(l) }
            Button("Cancel", role: .cancel) {}
        } message: { l in
            Text(PruneText.of(Self.message(l.max, l.going), Labs.prunePluginsLine, pluginsOn: true))
        }
    }

    private func pick(_ value: Int) {
        let going = (try? services.chats.pushedOutAt(maxSessions: value)) ?? []
        if going.isEmpty {
            bridge.settings.maxSavedSessions = value
            bridge.touch()
        } else {
            lowering = Lowering(max: value, going: going)
        }
    }

    /// Sets the limit and deletes now, as the chat's own prune does after an answer. The open chat, when it goes, becomes a
    /// new chat, as a deleted one does: opening an old chat doesn't make it newer.
    private func deleteNow(_ l: Lowering) {
        bridge.settings.maxSavedSessions = l.max
        bridge.touch()
        let max = l.max
        let going = Set(l.going.map(\.id))
        Task {
            // What the plugins kept of their answers (Press's projects) goes with the chats, only those really deleted.
            let gone = (try? await services.background { $0.chats.pruneAnswers(maxSessions: max).answers }) ?? []
            Labs.shared.eraseAnswers(gone)
            // As AppModel.deleteSession: Settings stays on screen; only a sidebar pointing at a deleted chat moves.
            if let open = model.chat?.sessionId, going.contains(open) { model.chat?.newChat() }
            if case .session(let id) = model.selection, going.contains(id) { model.selection = .newChat }
            model.reloadSessions()
        }
    }

    /// "Keeping 5 chats deletes “A” and 2 more."
    private static func message(_ max: Int, _ going: [ChatSession]) -> String {
        let title = going[0].title
        if going.count > 1 {
            return String(localized: "Keeping \(max) chats deletes “\(title)” and \(going.count - 1) more.")
        }
        return String(localized: "Keeping \(max) chats deletes “\(title)”.")
    }
}
