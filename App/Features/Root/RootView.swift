import SwiftUI

/// Launch → setup or the main split view, under the app lock when it's on.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        #if os(macOS)
        // The Mac's sidebar sits in its own layer above an overlay: a locked BOAR shows only the lock screen.
        if let lock = model.lock, lock.enabled, lock.locked {
            LockScreen(lock: lock)
        } else {
            main
        }
        #else
        main
        #endif
    }

    private var main: some View {
        content
            .groupedFormStyle()
            // Under the lock screen nothing is reachable: no keyboard, no VoiceOver, no Return to send.
            .disabled(model.lock.map { $0.enabled && $0.locked } ?? false)
            .accessibilityHidden(model.lock.map { $0.enabled && $0.locked } ?? false)
            .overlay {
                if let lock = model.lock, lock.enabled {
                    if lock.locked {
                        LockScreen(lock: lock)
                    } else if coversContent {
                        PrivacyCover()
                    }
                }
            }
            .onChange(of: IntentInbox.shared.question) { _, _ in model.drainInbox() }
            .onChange(of: IntentInbox.shared.sessionId) { _, _ in model.drainInbox() }
    }

    /// The iPhone covers the chats in the app switcher; a Mac window behind another app stays readable, so the cover
    /// shows only once it is hidden or minimized.
    private var coversContent: Bool {
        #if os(macOS)
        scenePhase == .background
        #else
        scenePhase != .active
        #endif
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
