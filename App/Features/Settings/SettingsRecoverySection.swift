import BoarCore
import SwiftUI

/// Start over (android RecoverySection): run setup again, reset the settings (setup opens again), erase everything. One row
/// each, the button on the right (android f5cc85bd); each that changes something asks first. Clearing the chats lives with
/// the chats.
struct SettingsRecoverySection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    let bridge: SettingsBridge
    @State private var confirmReset = false
    @State private var confirmPurge = false
    @State private var purging = false

    private var answering: Bool { model.chat?.isAnswering ?? false }

    var body: some View {
        Section {
            SettingsActionRow("Onboarding", note: Text("Run the first-time setup again: scan the \(Platform.deviceNoun), pick a model.")) {
                SettingsRowButton("Launch", action: model.reopenSetup)
                    .accessibilityIdentifier("settings.onboarding")
            }
            // Defaults back without the multi-GB re-download Delete All Data costs.
            SettingsActionRow("Reset Settings", note: Text("Display, answer style and engine back to defaults. Models, chats and the lock stay.")) {
                SettingsRowButton("Reset") { confirmReset = true }
                    .accessibilityIdentifier("settings.reset")
            }
            SettingsActionRow("Delete All Data", note: purging ? Text("Erasing…") : Text("Models, search indexes and chats. The app starts over.")) {
                SettingsRowButton("Delete", danger: true) { confirmPurge = true }
                    .disabled(purging || answering)
                    .accessibilityIdentifier("settings.deleteAll")
            }
        } header: {
            BoarHeader {
                Text("Start Over")
            }
        }
        .confirmationDialog("Reset all settings?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset Settings", role: .destructive, action: resetSettings)
        } message: {
            Text("Settings go back to their defaults and setup opens again. Your models, packs, chats, documents and the lock are kept.")
        }
        .confirmationDialog("Erase all data?", isPresented: $confirmPurge, titleVisibility: .visible) {
            Button("Erase All Data", role: .destructive, action: erase)
        } message: {
            Text("This can't be undone. Every downloaded model, knowledge pack, document and chat is deleted, and setup starts over.")
        }
    }

    private func resetSettings() {
        services.settings.resetPreferences()
        // BOAR's own avatar again; the avatars unlocked stay unlocked (android SettingsScreen).
        services.vault.equip(nil)
        services.backend = .llama
        model.themeWasReset()
        bridge.touch()
        Task {
            await services.host.unload()
            await model.chat?.refreshSettings()
            model.reopenSetup()
        }
    }

    private func erase() {
        purging = true
        Task {
            await DataPurge.eraseAll(services: services, lock: model.lock)
            purging = false
            model.themeWasReset()
            model.reloadSessions()
            await model.chat?.refreshSettings()
            model.reopenSetup()
        }
    }
}
