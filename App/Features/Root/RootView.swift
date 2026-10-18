import SwiftUI

/// Launch → setup or the main split view, under the app lock when it's on.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            .groupedFormStyle()
            .overlay {
                if let lock = model.lock, lock.enabled {
                    if lock.locked {
                        LockScreen(lock: lock)
                    } else if scenePhase != .active {
                        PrivacyCover()
                    }
                }
            }
            .onChange(of: IntentInbox.shared.question) { _, _ in model.drainInbox() }
            .onChange(of: IntentInbox.shared.sessionId) { _, _ in model.drainInbox() }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .launching:
            LaunchView()
        case .failed(let message):
            ContentUnavailableView {
                Label("BOAR couldn't open its library", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { Task { await model.start() } }
                    .buttonStyle(.borderedProminent)
            }
        case .setup:
            if let setup = model.setup {
                SetupView(flow: setup)
            }
        case .ready:
            if let chat = model.chat {
                MainSplitView(chat: chat)
            }
        }
    }
}
