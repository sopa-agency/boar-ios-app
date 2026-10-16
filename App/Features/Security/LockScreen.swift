import SwiftUI

/// Covers BOAR while the app lock is closed (android PinScreens.kt's unlock screen, with Face ID instead of a PIN pad).
struct LockScreen: View {
    let lock: AppLock
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.boarTheme) private var theme
    @State private var confirmErase = false
    /// Face ID is offered by itself once per lock (its own sheet makes the scene inactive and active again).
    @State private var autoPrompted = false

    var body: some View {
        ZStack {
            Rectangle().fill(.background)
            AmbientBackground()
            VStack(spacing: 20) {
                Image("Brand/mascot")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88, height: 88)
                    .accessibilityHidden(true)
                Text("BOAR is locked")
                    .font(BrandFont.titleLarge)
                Text("Your saved chats are encrypted on this iPhone.")
                    .font(BrandFont.subtext)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if lock.keyLost {
                    Text("The key that opens your chats is gone (this iPhone's passcode was turned off). The chats can't be read any more.")
                        .font(BrandFont.subtext)
                        .foregroundStyle(theme.danger)
                        .multilineTextAlignment(.center)
                    Button("Erase Chats and Turn Off the Lock", role: .destructive) { confirmErase = true }
                        .buttonStyle(.borderedProminent)
                        .tint(theme.danger)
                } else {
                    Button {
                        Task { await lock.unlock() }
                    } label: {
                        Label("Unlock with \(lock.methodName)", systemImage: lock.methodSymbol)
                            .font(BrandFont.bodyMedium)
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(lock.busy)
                }
                if let error = lock.error {
                    Text(error)
                        .font(BrandFont.caption)
                        .foregroundStyle(theme.danger)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(32)
            .frame(maxWidth: 420)
        }
        .ignoresSafeArea()
        .task(id: scenePhase) {
            // Asks right away when BOAR comes to the front, as other locked apps do.
            guard scenePhase == .active, !autoPrompted, lock.locked, !lock.keyLost else { return }
            autoPrompted = true
            await lock.unlock()
        }
        .confirmationDialog("Erase all chats?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Erase Chats", role: .destructive) { Task { await lock.eraseChatsAndReset() } }
        } message: {
            Text("Every saved chat is deleted. Models, documents and settings stay.")
        }
    }
}

/// Hides the content in the app switcher's snapshot while the app lock is on.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial)
            Image("Brand/mascot")
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }
}
