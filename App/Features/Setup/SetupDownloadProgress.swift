import BoarModels
import SwiftUI

/// The guide's last page while BOAR isn't ready (android SetupDownloadProgress, Dec 7): where the download is, right there,
/// the same hero the details page shows, then each file and the library, with the fix when one stops. A failure no longer
/// hides behind a button.
struct SetupDownloadProgress: View {
    let flow: SetupFlow
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DownloadHero(flow: flow)
            ForEach(flow.downloads) { d in
                Divider()
                DownloadRow(progress: d)
            }
            Divider()
            IndexRow(flow: flow)
            if flow.stalled {
                Button("Restart Downloads", icon: Symbols.retry, action: flow.restartDownloads)
                Text("Downloads not moving? Restarting keeps the bytes already on the \(Platform.deviceNoun).")
                    .font(.boar("ui.caption"))
                    .foregroundStyle(.boar(.muted))
            }
            if flow.indexPhase == .error {
                Button("Try Again", icon: Symbols.retry, action: flow.retryIndex)
                if let error = flow.indexError {
                    Text(verbatim: error)
                        .font(.boar("ui.caption"))
                        .foregroundStyle(.boar(.danger))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(palette.bgCard), in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(palette.borderSubtle)))
    }
}
