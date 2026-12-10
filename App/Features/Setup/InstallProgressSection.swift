import BoarModels
import SwiftUI

/// The install step's title and overall progress: the download, then the library index.
struct InstallProgressSection: View {
    let flow: SetupFlow
    let title: LocalizedStringKey

    private var fraction: Double { flow.totalBytes > 0 ? Double(flow.doneBytes) / Double(flow.totalBytes) : 0 }

    var body: some View {
        SetupHeader(title: title,
                    message: flow.allPresent
                        ? "BOAR is indexing your library so it can search it. No internet needed for this part."
                        : "This is the only time BOAR uses the internet. Downloads continue in the background.")
        Section {
            DownloadHero(flow: flow)
        }
        .boarRowBackground()
    }
}

/// Where the download is (android's hero): the bytes while files arrive, then the library index. A failure says so at the
/// top and lists what failed, with Try Again and, when the space ran out, a smaller package (adam, Dec 7: it sat at 99% and
/// the reason was a scroll away). The step's list and the guide's last page both show it.
struct DownloadHero: View {
    let flow: SetupFlow

    private var fraction: Double { flow.totalBytes > 0 ? Double(flow.doneBytes) / Double(flow.totalBytes) : 0 }
    private var failedNow: Bool { !flow.allPresent && !flow.failed.isEmpty }

    var body: some View {
        if failedNow {
            Text("Download failed")
                .textCase(.uppercase)
                .font(.boar("ui.micro").bold())
                .foregroundStyle(.boar(.danger))
        }
        if !flow.allPresent {
            ProgressView(value: fraction) {
                Text("\(FeatureFormat.megabytes(flow.doneBytes)) of \(FeatureFormat.megabytes(flow.totalBytes))")
                    .monospacedDigit()
            } currentValueLabel: {
                if !failedNow, let eta = FeatureFormat.eta(flow.etaSeconds.map(Double.init)) { Text("About \(eta) left") }
            }
            .tint(failedNow ? .red : nil)
            if failedNow {
                ForEach(flow.failed) { f in
                    Text(verbatim: "\(f.asset.packLabel): \(f.error ?? "")")
                        .font(.boar("ui.body"))
                        .foregroundStyle(.boar(.danger))
                }
                Button("Try Again", icon: Symbols.retry, action: flow.retry)
                // Out of space: a smaller package (the packages step again).
                if flow.failed.contains(where: \.storage) {
                    Button("Choose a Smaller Package", systemImage: "arrow.down.right.and.arrow.up.left", action: flow.smallerPackage)
                }
            }
        } else if flow.indexTotal > 0 {
            ProgressView(value: Double(flow.indexDone), total: Double(flow.indexTotal)) {
                Text("\(flow.indexDone.formatted()) of \(flow.indexTotal.formatted()) articles")
                    .monospacedDigit()
            } currentValueLabel: {
                if let eta = FeatureFormat.eta(flow.indexEtaSeconds.map(Double.init)) { Text("About \(eta) left") }
            }
        } else {
            ProgressView {
                Text("Preparing the library for search…")
            }
        }
    }
}
