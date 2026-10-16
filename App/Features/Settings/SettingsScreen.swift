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
            SettingsToneSection(services: services, bridge: bridge)
            SettingsModelsSection(services: services)
            SettingsKnowledgeSection(services: services)
            SettingsMemorySection(services: services, bridge: bridge)
            SettingsDisplaySection(bridge: bridge)
            if let lock = model.lock { SettingsSecuritySection(lock: lock) }
            SettingsVoiceSection(bridge: bridge)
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
            SettingsRecoverySection(services: services, bridge: bridge)
        }
        .navigationTitle(AppScreen.settings.title)
        .onDisappear {
            // The tone, Deep Research, technical details and model may have changed.
            Task { await model.chat?.refreshSettings() }
        }
    }
}
