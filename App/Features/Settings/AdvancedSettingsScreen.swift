import BoarAppleAI
import BoarCore
import SwiftUI

/// Settings → Advanced: technical details, answer length, routing and memory, the answer engine, and the tools for
/// people who want to look under the hood (engine tweaks, iPhone & storage, benchmark).
struct AdvancedSettingsScreen: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    let bridge: SettingsBridge

    var body: some View {
        @Bindable var model = model
        let personalityId = bridge.read { $0.personalityId }
        let deep = bridge.read { $0.deepResearchMode }
        let summarize = bridge.read { $0.autoSummarize }
        let turns = bridge.read { $0.historyTurnThreshold }
        let apple = model.appleModelAvailability
        Form {
            Section {
                Toggle("Show Technical Details", isOn: bridge.binding({ $0.showLiveStats }, { $0.showLiveStats = $1 }))
            } footer: {
                Text("Shows timings and speed under each answer.")
            }

            Section {
                Picker("Answer Length", selection: bridge.binding({ AnswerLength(tokens: $0.maxTokensChoice) }, { $0.maxTokensChoice = $1.tokens })) {
                    ForEach(AnswerLength.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                Toggle("Adaptive Routing", isOn: bridge.binding({ $0.adaptiveRoutingEnabled }, { $0.adaptiveRoutingEnabled = $1 }))
            } header: {
                Text("Answers")
            } footer: {
                Text("Auto fits the answer style (up to \(AppSettings.autoMaxTokens(personalityId: personalityId, deepResearch: deep)) tokens now). Shorter is faster. Adaptive Routing picks the best installed model for each question.")
            }

            Section {
                Toggle("Summarize Older Turns", isOn: bridge.binding({ $0.autoSummarize }, { $0.autoSummarize = $1 }))
                Stepper(value: bridge.binding({ $0.historyTurnThreshold }, { $0.historyTurnThreshold = $1 }), in: 2...12, step: 2) {
                    Text("Keep \(turns) Recent Turns")
                        .monospacedDigit()
                }
                .disabled(!summarize)
            } header: {
                Text("Chat Memory")
            } footer: {
                Text("Long chats keep their context: older turns are condensed and the most recent ones stay word for word.")
            }

            Section {
                Picker("Answer Engine", selection: $model.backendChoice) {
                    Text("Downloaded Model").tag(ModelBackend.llama)
                    Text("Apple Intelligence").tag(ModelBackend.apple)
                        .selectionDisabled(!apple.isAvailable)
                }
                .pickerStyle(.navigationLink)
            } footer: {
                VStack(alignment: .leading) {
                    Text("Downloaded Model answers with the model you chose in Models. Apple Intelligence uses Apple's built-in model on iPhones that have it.")
                    if !apple.isAvailable {
                        Text(apple.userMessage)
                    }
                }
            }

            Section {
                NavigationLink {
                    EngineTweaksScreen(services: services, bridge: bridge)
                } label: {
                    LabeledContent {
                        Text(bridge.read { $0.engineTweaks.isAuto } ? "Auto" : "Custom")
                    } label: {
                        Label("Engine Tweaks", systemImage: "slider.horizontal.below.rectangle")
                    }
                }
                NavigationLink {
                    DeviceInfoScreen(services: services)
                } label: {
                    Label("iPhone & Storage", systemImage: "iphone")
                }
                if let evaluation = model.evaluation {
                    NavigationLink {
                        EvaluationScreen(controller: evaluation, chatBusy: model.chat?.isAnswering ?? false)
                    } label: {
                        Label("Benchmark", systemImage: Symbols.benchmark)
                    }
                }
            }

            Section {
                Button("Run Setup Again", systemImage: Symbols.retry) { model.reopenSetup() }
            } footer: {
                Text("Checks your models and library again.")
            }
        }
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
    }
}
