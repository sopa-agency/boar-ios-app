import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

/// Settings, one simple page for everyone (android SettingsScreen.kt, 2.1.0, BOAR-81): how BOAR looks and speaks, the chats
/// it keeps, who can open it, its plugins, recovery and About. No profiles. How BOAR answers is the chat's style button
/// (`ToneSheet`, with Deep Research); the builders' rows (engine, answer length, memory, diagnostics) are under Advanced
/// until Evaluation's Device setup comes to iOS (Android has them there).
///
/// Not ported: Android's text size (Dynamic Type replaces it), orientation, and the language picker (iOS sets each app's
/// language in the system Settings app; the app follows it, English or Portuguese). A page this one opens (About, Advanced,
/// Avatars) returns to the same scroll: the navigation stack keeps it, and nothing here folds (android 7ab2fa6c).
struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    @State private var bridge: SettingsBridge

    init(services: BoarServices) {
        self.services = services
        _bridge = State(initialValue: SettingsBridge(settings: services.settings))
    }

    var body: some View {
        BoarForm {
            // The chat's engine setup isn't Auto: said here, with the way back (android BOAR-81).
            SettingsCustomSetupLine(services: services, bridge: bridge)
            SettingsDisplaySection(bridge: bridge)
            SettingsAnswersSection(services: services, bridge: bridge)
            SettingsVoiceSection(bridge: bridge)
            SettingsMemorySection(services: services, bridge: bridge)
            if let lock = model.lock { SettingsSecuritySection(lock: lock) }
            if LabsBuild.experimental { SettingsPluginsSection() }
            // iOS: the builders' rows wait here for Evaluation's Device setup (android 2.1.0 moved them there).
            Section {
                NavigationLink {
                    AdvancedSettingsScreen(services: services, bridge: bridge)
                } label: {
                    SettingsLabel("Advanced", symbol: Symbols.advanced)
                }
            }
            SettingsRecoverySection(services: services, bridge: bridge)
            // The last row: About BOAR.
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
        .debugPush("settings-advanced") { AdvancedSettingsScreen(services: services, bridge: bridge) }
        .debugPush("settings-engine") { EngineTweaksScreen(services: services, bridge: bridge) }
        .debugPush("device-info") { DeviceInfoScreen(services: services) }
        .debugPush("avatars") { BoarAvatarsScreen(vault: services.vault) }
        .onDisappear {
            // Technical details, the engine setup and the model may have changed.
            Task { await model.chat?.refreshSettings() }
        }
    }
}

/// "Chat setup: custom, from Evaluation" with Reset to Auto (android `CustomSetupLine`): only when the chat's engine setup
/// isn't Auto, so nobody is left on a bad setup without seeing it (BOAR-81). Android's restart toast for a custom CPU build
/// has no counterpart: iOS ships one llama.cpp build and has no CPU build setting.
struct SettingsCustomSetupLine: View {
    let services: BoarServices
    let bridge: SettingsBridge

    var body: some View {
        if !bridge.read({ $0.engineTweaks.isAuto }) {
            Section {
                HStack(spacing: 10) {
                    Text("Chat setup: custom, from Evaluation")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Reset to Auto") {
                        services.settings.engineTweaks = EngineTweaks()
                        bridge.touch()
                        // As a change in Engine Tweaks: the model reloads with Auto on the next answer, after one being written.
                        services.reloadForTweaks()
                    }
                    .fontWeight(.bold)
                    .foregroundStyle(.boar(.link))
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("settings.resetToAuto")
                }
            }
        }
    }
}

/// Settings › Plugins (android `PluginsSection`, BOAR-81): what plugins are, the Plugins switch with its storage limit, and
/// the plugins list. Only in a build with plugins.
struct SettingsPluginsSection: View {
    @State private var labs = Labs.shared
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { labs.labsOn }, set: { labs.labsOn = $0 })) {
                SettingsLabel("Plugins", symbol: Symbols.labs)
            }
            .accessibilityIdentifier("settings.plugins")
            // android LabHooks.SettingsRow: the storage limit shows while Plugins is on.
            if labs.labsOn {
                Picker(selection: Binding(get: { labs.storageLimit }, set: { labs.storageLimit = $0 })) {
                    ForEach(Labs.storageLimitChoices, id: \.self) { Self.storageLimitTitle($0).tag($0) }
                } label: {
                    SettingsLabel("BOAR's Storage Limit", symbol: "internaldrive.fill")
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("settings.storageLimit")
                Button { model.selection = .screen(.labs) } label: {
                    Text("Open Plugins").foregroundStyle(.boar(.link))
                }
                .accessibilityIdentifier("settings.openPlugins")
            }
        } header: {
            BoarHeader {
                Text("Plugins")
            }
        } footer: {
            BoarFooter {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Extra tools in the menu and under answers. Each one can be switched on or off.")
                    if labs.labsOn {
                        Text("How much space BOAR's models and packs may take. No Limit: only the \(Platform.deviceNoun)'s free space counts.")
                    }
                }
            }
        }
    }

    private static func storageLimitTitle(_ choice: String) -> Text {
        switch choice {
        case "auto": Text("Auto (50 GB)")
        case "none": Text("No Limit")
        default: Text(verbatim: "\(choice) GB")
        }
    }
}
