import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

struct SettingsRecoverySection: View {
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
            Text("Setup checks the models and library again. Reset Settings puts the appearance, answer style, Deep Research, Advanced tweaks and display options back to their defaults; models, chats, documents and the lock stay. Erase All Data deletes every model, pack, document and chat on this iPhone.")
        }
        .confirmationDialog("Reset all settings?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                services.settings.resetPreferences()
                services.backend = .llama
                model.appearance = .system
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
                    model.appearance = .system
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
