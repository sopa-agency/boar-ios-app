import SwiftUI

/// Appearance (System / Light / Dark) and haptics.
struct SettingsDisplaySection: View {
    @Environment(AppModel.self) private var model
    let bridge: SettingsBridge

    var body: some View {
        @Bindable var model = model
        Section {
            Picker("Appearance", selection: $model.appearance) {
                ForEach(AppAppearance.allCases) { appearance in
                    Text(appearance.title).tag(appearance)
                }
            }
            Toggle(isOn: bridge.binding({ $0.hapticsEnabled }, { $0.hapticsEnabled = $1 })) {
                Text("Haptic Feedback")
                Text("A tap when you send and when an answer finishes.")
            }
        } header: {
            Text("Display")
        } footer: {
            Text("Text size follows the iPhone's Dynamic Type setting.")
        }
    }
}
