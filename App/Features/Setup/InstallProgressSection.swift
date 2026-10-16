import SwiftUI

/// The install step's overall download progress, with the explanation in the footer.
struct InstallProgressSection: View {
    let flow: SetupFlow

    private var fraction: Double { flow.totalBytes > 0 ? Double(flow.doneBytes) / Double(flow.totalBytes) : 0 }

    var body: some View {
        Section {
            if !flow.allPresent {
                ProgressView(value: fraction) {
                    Text("\(FeatureFormat.megabytes(flow.doneBytes)) of \(FeatureFormat.megabytes(flow.totalBytes))")
                        .monospacedDigit()
                } currentValueLabel: {
                    if let eta = FeatureFormat.eta(flow.etaSeconds.map(Double.init)) { Text("About \(eta) left") }
                }
            } else {
                ProgressView {
                    Text("Preparing the library for search…")
                }
            }
        } footer: {
            Text(flow.allPresent
                 ? "No internet needed for this part."
                 : "This is the only time BOAR uses the internet. Downloads continue in the background.")
        }
    }
}
