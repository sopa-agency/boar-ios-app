import BoarCore
import SwiftUI

/// Settings in BOAR Simple: the lock, the appearance, Delete Everything and About. Nothing else; language and text size
/// follow the system.
struct SimpleSettingsScreen: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    @State private var confirmErase = false
    @State private var erasing = false

    private var answering: Bool { model.chat?.isAnswering ?? false }

    var body: some View {
        BoarForm {
            if let lock = model.lock { SettingsSecuritySection(lock: lock) }
            Section {
                Picker(selection: Binding(get: { model.theme }, set: { model.setTheme($0) })) {
                    Text("System").tag(ThemeChoice.system)
                    Text("Light").tag(ThemeChoice.theme(BoarPalette.paper.id))
                    Text("Dark").tag(ThemeChoice.theme(BoarPalette.moonlight.id))
                } label: {
                    SettingsLabel("Appearance", symbol: Symbols.theme)
                }
                .pickerStyle(.menu)
            } header: {
                BoarHeader { Text("Appearance") }
            } footer: {
                BoarFooter { Text("Language and text size follow your \(Platform.deviceNoun)'s settings.") }
            }
            Section {
                Button(role: .destructive) {
                    confirmErase = true
                } label: {
                    Label(erasing ? "Deleting…" : "Delete Everything", systemImage: "xmark.bin")
                        .foregroundStyle(.boar(.danger))
                }
                .disabled(erasing || answering)
            } footer: {
                BoarFooter { Text("Deletes your chats and what BOAR downloaded, then starts over.") }
            }
            Section {
                NavigationLink {
                    AboutScreen()
                } label: {
                    SettingsLabel("About BOAR", symbol: "info")
                }
            }
        }
        .navigationTitle(AppScreen.settings.title)
        .inlineNavigationTitle()
        .confirmationDialog("Delete everything?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Delete Everything", role: .destructive, action: erase)
        } message: {
            Text("This can't be undone. Every chat and everything BOAR downloaded is deleted, and BOAR starts over.")
        }
    }

    private func erase() {
        erasing = true
        Task {
            await DataPurge.eraseAll(services: services, lock: model.lock)
            erasing = false
            model.themeWasReset()
            model.reloadSessions()
            await model.chat?.refreshSettings()
            model.reopenSetup()
        }
    }
}
