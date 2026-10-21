import SwiftUI

extension AppModel {
    /// The lock is on and the chats must not show: locked, or (on iPhone) leaving the foreground, when the app switcher
    /// takes its snapshot.
    func shieldsChats(scenePhase: ScenePhase) -> Bool {
        guard let lock, lock.enabled else { return false }
        #if os(macOS)
        return lock.locked
        #else
        return lock.locked || scenePhase != .active
        #endif
    }
}

/// Sheets sit above the lock screen and the privacy cover, so a sheet over the chat closes, without animation, as soon as
/// the chats are shielded.
private struct ClosesWhenShielded: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    let close: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: model.shieldsChats(scenePhase: scenePhase)) { _, shielded in
            guard shielded else { return }
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t, close)
        }
    }
}

extension View {
    func closesWhenShielded(_ close: @escaping () -> Void) -> some View {
        modifier(ClosesWhenShielded(close: close))
    }
}
