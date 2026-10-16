import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

struct SettingsSecuritySection: View {
    @Bindable var lock: AppLock

    var body: some View {
        Section {
            if lock.available || lock.enabled {
                Toggle(isOn: $lock.enabledChoice) {
                    Label("Lock with \(lock.methodName)", systemImage: lock.methodSymbol)
                }
                .disabled(lock.busy)
            } else {
                Label("Set a passcode for this iPhone in Settings to lock BOAR.", systemImage: "lock.slash")
                    .font(.footnote)
            }
            if let error = lock.error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Security")
        } footer: {
            Text(lock.enabled
                 ? "On. Chats are stored encrypted; the key stays in this iPhone's Keychain and opens only after \(lock.methodName)."
                 : "Off. Anyone who can open this iPhone can read your chats in BOAR.")
        }
    }
}
