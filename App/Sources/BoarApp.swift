import CoreSpotlight
import SwiftUI

/// BOAR: an offline research assistant. First-run setup until the required models are on the phone, then the chat
/// with past sessions in the sidebar.
@main
struct BoarApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    #if DEBUG && os(macOS)
    init() { DebugSnapshot.probeWindows() }
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(model.appearance.colorScheme)
                .task { await model.start() }
                // A chat tapped in Spotlight.
                .onContinueUserActivity(CSSearchableItemActionType) { IntentInbox.shared.open($0) }
        }
        #if os(macOS)
        // The chat window opens at every launch, also one started in the background (UI capture).
        .defaultLaunchBehavior(.presented)
        .defaultSize(width: 1100, height: 760)
        #endif
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: model.didEnterBackground()
            case .active: model.didBecomeActive()
            default: break
            }
        }
        // Downloads that finished while BOAR was suspended or not running.
        .backgroundTask(.urlSession(BackgroundDownloads.identifier)) {
            await BackgroundDownloads.shared.handleEvents()
        }
    }
}
