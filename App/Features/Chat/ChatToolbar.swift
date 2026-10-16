import BoarAnswer
import SwiftUI

/// The chat's toolbar: live speed (technical details on), the answer style, and a new chat.
struct ChatToolbar: ToolbarContent {
    let chat: ChatController
    let onTones: () -> Void
    let onNewChat: () -> Void

    var body: some ToolbarContent {
        if chat.technicalDetails, chat.activity == .generating, let tps = chat.liveTokPerSec {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(Receipt.rate(tps)) tok/s")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(Receipt.rate(tps)) tokens per second")
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Answer Style", systemImage: chat.deepResearch ? "flask.fill" : "text.bubble", action: onTones)
            Button("New Chat", systemImage: "square.and.pencil", action: onNewChat)
                .disabled(chat.isAnswering)
        }
    }
}
