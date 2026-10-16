import BoarCore
import SwiftUI

/// Chats: automatic titles and how many saved chats to keep.
struct SettingsMemorySection: View {
    let bridge: SettingsBridge

    var body: some View {
        Section {
            Toggle("Generate Chat Titles", isOn: bridge.binding({ $0.autoGenerateTitles }, { $0.autoGenerateTitles = $1 }))
            Picker("Saved Chats to Keep", selection: bridge.binding({ $0.maxSavedSessions }, { $0.maxSavedSessions = $1 })) {
                ForEach([5, 10, 25, 50], id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            .pickerStyle(.menu)
        } header: {
            Text("Chats")
        } footer: {
            Text("New chats are named from your first message. Older chats are removed past the limit.")
        }
    }
}
