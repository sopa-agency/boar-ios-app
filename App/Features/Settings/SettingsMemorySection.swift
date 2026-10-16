import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

struct SettingsMemorySection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    let bridge: SettingsBridge
    @State private var confirmClear = false
    @State private var cleared = false

    var body: some View {
        Section {
            Toggle(isOn: bridge.binding({ $0.autoSummarize }, { $0.autoSummarize = $1 })) {
                Text("Summarize Older Turns")
                Text("Condenses older turns so long chats keep their context.")
            }
            Toggle(isOn: bridge.binding({ $0.autoGenerateTitles }, { $0.autoGenerateTitles = $1 })) {
                Text("Generate Chat Titles")
                Text("Names new chats from your first message.")
            }
            Picker("Recent Turns Before Summarizing", selection: bridge.binding({ $0.historyTurnThreshold }, { $0.historyTurnThreshold = $1 })) {
                ForEach([4, 6, 8, 12], id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            Picker("Saved Chats to Keep", selection: bridge.binding({ $0.maxSavedSessions }, { $0.maxSavedSessions = $1 })) {
                ForEach([5, 10, 25, 50], id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            Button(cleared ? "Chat History Cleared" : "Clear All Chat History", role: .destructive) { confirmClear = true }
                .disabled(cleared || (model.chat?.isAnswering ?? false))
        } header: {
            Text("Memory & Context")
        }
        .confirmationDialog("Clear all chat history?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear All", role: .destructive) {
                Task {
                    _ = try? await services.background { try $0.chats.clearAll() }
                    cleared = true
                    model.reloadSessions()
                    await model.chat?.refreshSettings()
                }
            }
        } message: {
            Text("This permanently deletes every saved chat and message on this iPhone.")
        }
    }
}
