import BoarModels
import SwiftUI

/// Step 4: the downloads and the library index, then "Open BOAR".
struct InstallStep: View {
    @Environment(AppModel.self) private var model
    let flow: SetupFlow

    private var title: LocalizedStringKey {
        if flow.finished { "Ready" } else if flow.allPresent { "Organizing BOAR's library" } else { "Installing" }
    }

    var body: some View {
        List {
            if flow.finished {
                SetupDoneSection(flow: flow)
            } else {
                InstallProgressSection(flow: flow)
                Section("Files") {
                    ForEach(flow.downloads) { d in
                        DownloadRow(progress: d)
                    }
                    IndexRow(flow: flow)
                }
                if flow.stalled {
                    Section {
                        Button("Restart Downloads", systemImage: "arrow.clockwise", action: flow.restartDownloads)
                    } footer: {
                        Text("Downloads not moving? Restarting keeps the bytes already on the iPhone.")
                    }
                }
                if !flow.failed.isEmpty {
                    Section("A download failed") {
                        Button("Try Again", systemImage: "arrow.clockwise", action: flow.retry)
                        if flow.failed.contains(where: \.storage) && flow.package == .encyclopedia {
                            Button("Choose a Smaller Package", systemImage: "arrow.down.right.and.arrow.up.left", action: flow.smallerPackage)
                        }
                    }
                }
                if flow.indexPhase == .error {
                    Section {
                        Button("Try Again", systemImage: "arrow.clockwise", action: flow.retryIndex)
                    } header: {
                        Text("Organizing the library failed")
                    } footer: {
                        Text(flow.indexError ?? "")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(title)
        .safeAreaInset(edge: .bottom) {
            if flow.finished {
                SetupBottomButton(title: "Open BOAR", action: model.finishSetup)
            }
        }
        .onChange(of: flow.finished) { _, done in
            if done { AccessibilityNotification.Announcement(String(localized: "Setup finished. BOAR is ready.")).post() }
        }
    }
}
