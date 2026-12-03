#if os(macOS)
import BoarCore
import SwiftUI

/// The Mac's Settings window (⌘,): the iPhone's Settings page split into General, Privacy and Advanced tabs, each a
/// grouped form in the theme (`BoarForm`'s cards, text colors and fonts). Changes reach the open chat at once.
struct MacSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.lock?.locked == true {
            ContentUnavailableView("BOAR is locked", systemImage: "lock.fill",
                                   description: Text("Unlock BOAR in its window to change settings."))
                .frame(width: 420, height: 240)
        } else if let services = model.services {
            MacSettingsTabs(services: services)
        } else {
            ProgressView("Opening BOAR")
                .frame(width: 420, height: 240)
        }
    }
}

private struct MacSettingsTabs: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    @State private var bridge: SettingsBridge

    init(services: BoarServices) {
        self.services = services
        _bridge = State(initialValue: SettingsBridge(settings: services.settings))
    }

    /// The iPhone's page in Android's order (2.1.0, no profiles): General has display, answers, voice and chats; Privacy the
    /// lock and Start Over; Plugins its section in a build with them; then the builders' tabs.
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                BoarForm {
                    SettingsCustomSetupLine(services: services, bridge: bridge)
                    SettingsDisplaySection(bridge: bridge)
                    SettingsAnswersSection(services: services, bridge: bridge)
                    SettingsVoiceSection(bridge: bridge)
                    SettingsMemorySection(services: services, bridge: bridge)
                }
                .formStyle(.grouped)
                .frame(width: 600, height: 620)
            }
            Tab("Privacy", systemImage: "hand.raised") {
                BoarForm {
                    if let lock = model.lock { SettingsSecuritySection(lock: lock) }
                    SettingsRecoverySection(services: services, bridge: bridge)
                }
                .formStyle(.grouped)
                .frame(width: 600, height: 380)
            }
            if LabsBuild.experimental {
                Tab("Plugins", systemImage: "puzzlepiece.extension") {
                    BoarForm {
                        SettingsPluginsSection()
                    }
                    .formStyle(.grouped)
                    .frame(width: 600, height: 380)
                }
            }
            Tab("Advanced", systemImage: "gearshape.2") {
                AdvancedSettingsScreen(services: services, bridge: bridge)
                    .formStyle(.grouped)
                    .frame(width: 600, height: 620)
            }
            Tab("Storage", systemImage: "internaldrive") {
                DeviceInfoScreen(services: services)
                    .formStyle(.grouped)
                    .frame(width: 600, height: 480)
            }
            Tab("Engine", systemImage: "slider.horizontal.3") {
                EngineTweaksScreen(services: services, bridge: bridge)
                    .formStyle(.grouped)
                    .frame(width: 600, height: 620)
            }
        }
        .onChange(of: bridge.version) {
            Task { await model.chat?.refreshSettings() }
        }
    }
}
#endif
