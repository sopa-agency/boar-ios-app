import BoarAppleAI
import BoarCore
import SwiftUI

/// Evaluation › Device Setup (android `DeviceSetup.kt`, 2.1.0, BOAR-81): the builders' rows that were in Settings ›
/// Advanced, so Settings is one simple page for everyone. Four groups: Engine (the answer engine, Engine Tweaks, the Mac's
/// address), Answering (answer length, adaptive routing, staged quotes, recent turns kept word for word), Memory (free
/// memory) and Diagnostics (technical details, this iPhone and its storage). The engine's settings apply to the chat from
/// its next answer.
///
/// iOS: Engine Tweaks stays a page of its own under Engine (a Form's pickers; Android lists the rows inline), and the debug
/// log stays on it. The answer engine and the Mac's address are iOS-only (Apple Intelligence, Mac on Your Network).
struct DeviceSetupSections: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    let bridge: SettingsBridge

    var body: some View {
        @Bindable var model = model
        let apple = model.appleModelAvailability
        Section {
            DrillDownPicker(title: "Engine", selection: $model.backendChoice, options: Self.engines(apple: apple.isAvailable)) {
                SettingsLabel("Engine", symbol: "cpu.fill")
            } current: {
                Self.engineName(model.backendChoice)
            }
            NavigationLink {
                EngineTweaksScreen(services: services, bridge: bridge)
            } label: {
                LabeledContent {
                    Text(bridge.read { $0.engineTweaks.isAuto } ? "Auto" : "Custom")
                } label: {
                    SettingsLabel("Engine Tweaks", symbol: Symbols.advanced)
                }
            }
        } header: {
            BoarHeader {
                Text("Engine")
            }
        } footer: {
            BoarFooter {
                VStack(alignment: .leading) {
                    Text("Apple Intelligence answers with Apple's built-in model where available; Mac on Your Network sends the writing to llama-server on another Mac.")
                    if !apple.isAvailable {
                        Text(apple.userMessage)
                    }
                }
            }
        }

        if model.backend == .remote {
            RemoteServerSection(settings: services.settings) {
                Task { await services.host.unload(); model.chat?.refreshModel() }
            }
        }

        Section {
            Picker(selection: bridge.binding({ AnswerLength(tokens: $0.maxTokensChoice) }, { $0.maxTokensChoice = $1.tokens })) {
                ForEach(AnswerLength.allCases) { Text($0.title).tag($0) }
            } label: {
                SettingsLabel("Answer Length", symbol: "text.alignleft")
            }
            .pickerStyle(.menu)
            Toggle(isOn: bridge.binding({ $0.adaptiveRoutingEnabled }, { $0.adaptiveRoutingEnabled = $1 })) {
                SettingsLabel("Adaptive Routing", symbol: "arrow.triangle.branch")
            }
            .accessibilityIdentifier("settings.adaptiveRouting")
            Toggle(isOn: bridge.binding({ $0.stagedQuotes }, { $0.stagedQuotes = $1 })) {
                SettingsLabel("Staged Quotes", symbol: "text.quote")
            }
            .accessibilityIdentifier("settings.stagedQuotes")
            Stepper(value: bridge.binding({ $0.historyTurnThreshold }, { $0.historyTurnThreshold = $1 }), in: 2...12, step: 2) {
                Text("Keep \(bridge.read { $0.historyTurnThreshold }) Recent Turns")
                    .monospacedDigit()
            }
            .disabled(!bridge.read { $0.autoSummarize })
        } header: {
            BoarHeader {
                Text("Answering")
            }
        } footer: {
            BoarFooter {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Auto fits the answer style (up to \(AppSettings.autoMaxTokens(personalityId: bridge.read { $0.personalityId }, deepResearch: bridge.read { $0.deepResearchMode })) tokens now).")
                    Text("Adaptive Routing picks the best installed model for each question.")
                    Text("Show the quotes from the sources before the answer. Turn it off if answers look wrong on your model.")
                }
            }
        }

        #if !os(macOS)
        Section {
            Toggle(isOn: bridge.binding({ $0.freeMemoryInBackground }, { $0.freeMemoryInBackground = $1 })) {
                SettingsLabel("Free Memory When I Leave BOAR", symbol: Symbols.memory)
            }
            if bridge.read({ $0.freeMemoryInBackground }) {
                Picker(selection: bridge.binding({ $0.freeMemoryAfterMinutes }, { $0.freeMemoryAfterMinutes = $1 })) {
                    Text("Auto").tag(Int?.none)
                    Text("Immediately").tag(Int?.some(0))
                    ForEach(FreeMemory.choicesMinutes, id: \.self) { m in
                        Text("\(m) min").tag(Int?.some(m))
                    }
                } label: {
                    SettingsLabel("Free Memory After", symbol: "timer")
                }
                .pickerStyle(.menu)
            }
        } header: {
            BoarHeader {
                Text("Memory")
            }
        } footer: {
            BoarFooter {
                Text("Shortly after you leave, when nothing is being answered, BOAR unloads the model, so the phone doesn't close BOAR to get its memory back. The next answer takes a few seconds longer to start.")
            }
        }
        #endif

        Section {
            Toggle(isOn: bridge.binding({ $0.showLiveStats }, { $0.showLiveStats = $1 })) {
                SettingsLabel("Show Technical Details", symbol: "chevron.left.forwardslash.chevron.right")
            }
            #if !os(macOS)
            // The Mac's Settings window has a Storage tab for it.
            NavigationLink {
                DeviceInfoScreen(services: services)
            } label: {
                SettingsLabel("\(Platform.deviceNoun) & Storage", symbol: .pack(.settingsHardware))
            }
            #endif
        } header: {
            BoarHeader {
                Text("Diagnostics")
            }
        } footer: {
            BoarFooter {
                Text("Shows timings under each answer, the live speed at the top of the chat, and the memory and storage bars in the menu.")
            }
        }
    }

    /// The engine choices; Apple Intelligence stays listed but can't be picked where it isn't available.
    private static func engines(apple: Bool) -> [DrillDownOption<ModelBackend>] {
        ModelBackend.allCases.map { DrillDownOption(value: $0, title: engineName($0), disabled: $0 == .apple && !apple) }
    }

    private static func engineName(_ backend: ModelBackend) -> Text {
        switch backend {
        case .llama: Text("Downloaded Model")
        case .apple: Text("Apple Intelligence")
        case .remote: Text("Mac on Your Network")
        }
    }
}

/// The folded heading over Device Setup on Evaluation's home page (android `SectionToggle`): ▸ closed, ▾ open.
struct SectionToggle: View {
    let title: LocalizedStringKey
    @Binding var open: Bool

    var body: some View {
        Button {
            withAnimation { open.toggle() }
        } label: {
            HStack {
                Text(title)
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: open ? "chevron.down" : "chevron.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(open ? [.isHeader, .isSelected] : .isHeader)
    }
}
