import BoarModels
import SwiftUI

/// Step 4's details, opened from the guide's download strip: the downloads and the library index, with the fixes when one
/// stops, and the way back to the guide.
struct InstallStep: View {
    let flow: SetupFlow

    private var title: LocalizedStringKey {
        if flow.finished { "Ready" } else if flow.allPresent { "Preparing Library" } else { "Installing" }
    }

    var body: some View {
        List {
            if flow.finished {
                SetupDoneSection(flow: flow)
            } else {
                InstallProgressSection(flow: flow, title: title)
                Section {
                    ForEach(flow.downloads) { d in
                        DownloadRow(progress: d)
                    }
                    .boarRowBackground()
                    IndexRow(flow: flow)
                        .boarRowBackground()
                }
                if flow.stalled {
                    Section {
                        Button("Restart Downloads", icon: Symbols.retry, action: flow.restartDownloads)
                    } footer: {
                        Text("Downloads not moving? Restarting keeps the bytes already on the \(Platform.deviceNoun).")
                    }
                    .boarRowBackground()
                }
                if flow.indexPhase == .error {
                    Section {
                        Button("Try Again", icon: Symbols.retry, action: flow.retryIndex)
                    } footer: {
                        Text(flow.indexError ?? "")
                    }
                    .boarRowBackground()
                }
            }
        }
        .groupedListStyle()
        .boarListBackground()
        .readableWidth()
        // The header is the first row: no extra list margin between it and the navigation bar.
        .contentMargins(.top, 0, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            SetupInstallFooter(flow: flow, backToSetup: { flow.showDetails(false) })
        }
        .onChange(of: flow.finished) { _, done in
            if done { AccessibilityNotification.Announcement(String(localized: "Setup finished. BOAR is ready.")).post() }
        }
    }
}

/// The details page's buttons (android InstallStep's footer): Open BOAR once it can open (finished, or a download failed),
/// with the way back to the guide, else just the way back; then Back to the packages once the download stopped (failed or
/// stalled), never while it runs or the index builds.
struct SetupInstallFooter: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let flow: SetupFlow
    let backToSetup: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if flow.canOpen {
                SetupBottomButton(title: "Open BOAR", action: { openBoar(flow, model) })
                SetupBottomButton(title: "Back to Setup", prominent: false, action: backToSetup)
            } else {
                SetupBottomButton(title: "Back to Setup", action: backToSetup)
            }
            if flow.canGoBackToPackages {
                SetupBackToPackages(flow: flow)
            }
        }
        .background(Color(palette.bgTerminal).ignoresSafeArea(edges: .bottom))
    }
}

/// "Open BOAR": the chat once setup finished; before that (a download failed) the chat opens with setup going on under it.
@MainActor
func openBoar(_ flow: SetupFlow, _ model: AppModel) {
    if flow.finished { model.finishSetup() } else { model.openSetupEarly() }
}

/// The quiet Back link to the packages step; leaving asks first while something is still missing (android `leave`).
struct SetupBackToPackages: View {
    let flow: SetupFlow
    @State private var asking = false

    var body: some View {
        Button {
            if flow.allPresent { withAnimation { flow.back() } } else { asking = true }
        } label: {
            Label("Back", icon: .pack(.arrowBack))
                .foregroundStyle(.boar(.muted))
        }
        .buttonStyle(.borderless)
        .padding(.bottom, 8)
        .alert("Go back to the packages?", isPresented: $asking) {
            Button("Go back") { withAnimation { flow.back() } }
            Button("Stay here", role: .cancel) {}
        } message: {
            Text("Downloads already running keep going while BOAR is open.")
        }
    }
}
