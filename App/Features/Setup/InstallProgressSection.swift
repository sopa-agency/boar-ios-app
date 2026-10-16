import BoarModels
import SwiftUI

/// What the install step is doing, with the overall download progress.
struct InstallProgressSection: View {
    let flow: SetupFlow

    private var fraction: Double { flow.totalBytes > 0 ? Double(flow.doneBytes) / Double(flow.totalBytes) : 0 }

    var body: some View {
        Section {
            if !flow.allPresent {
                ProgressView(value: fraction) {
                    Text("\(Units.formatBytes(flow.doneBytes)) of \(Units.formatBytes(flow.totalBytes))")
                        .monospacedDigit()
                } currentValueLabel: {
                    if let eta = flow.etaSeconds { Text("About \(max(1, eta / 60)) min left") }
                }
            }
        } header: {
            Text(flow.allPresent
                 ? "BOAR is sorting the articles it downloaded so it can find them fast. No internet needed."
                 : "This is the only time BOAR uses the internet. Downloads continue in the background.")
        }
    }
}
