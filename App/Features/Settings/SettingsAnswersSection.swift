import BoarCore
import BoarRAG
import SwiftUI

/// Answers (android Settings › Answers, adam 1 Dec): Read more sources, S1-1000 in the chat (`SearchArm`). Shown only on a
/// phone that qualifies (12 GB); off by default; Deep Research reads more there anyway. Not in BOAR Simple, whose own
/// settings screen has no such area.
struct SettingsAnswersSection: View {
    let services: BoarServices
    let bridge: SettingsBridge

    var body: some View {
        if !Edition.isSimple, SearchArm.qualifies(totalRamBytes: services.totalRamBytes) {
            Section {
                Toggle(isOn: bridge.binding({ $0.readMoreSources }, { $0.readMoreSources = $1 })) {
                    SettingsLabel("Read more sources", symbol: Symbols.sources)
                }
            } header: {
                BoarHeader { Text("Answers") }
            } footer: {
                BoarFooter { Text("Reads more of the top articles, so the first word takes longer.") }
            }
        }
    }
}
