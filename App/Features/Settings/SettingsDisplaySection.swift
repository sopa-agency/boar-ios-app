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
            .pickerStyle(.menu)
            Toggle("Haptics", isOn: bridge.binding({ $0.hapticsEnabled }, { $0.hapticsEnabled = $1 }))
        } header: {
            Text("Appearance")
        } footer: {
            Text("Haptics tap when you send and when an answer finishes. Text size follows your iPhone's Dynamic Type setting.")
        }
    }
}
