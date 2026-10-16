import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

struct SettingsToneSection: View {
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
                .font(.footnote)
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
