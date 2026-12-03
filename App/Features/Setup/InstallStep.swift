import BoarModels
import SwiftUI

/// Step 4: the downloads and the library index, then "Open BOAR".
struct InstallStep: View {
    @Environment(AppModel.self) private var model
    let flow: SetupFlow
    @State private var touring = false

    private var title: LocalizedStringKey {
        if flow.finished { "Ready" } else if flow.allPresent { "Preparing Library" } else { "Installing" }
    }

    var body: some View {
        List {
            if flow.finished {
                SetupDoneSection(flow: flow)
            } else {
                InstallProgressSection(flow: flow, title: title)
                // While it downloads or indexes: the tour sets BOAR up, with the download live on top.
                Section {
                    Button(action: openTour) {
                        Label {
                            VStack(alignment: .leading) {
                                Text("Set Up BOAR While You Wait")
                                Text("Answer style, theme, lock and voice. About 2 minutes.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "slider.horizontal.3")
                        }
                    }
                } header: {
                    Text("While You Wait")
                }
                Section {
                    ForEach(flow.downloads) { d in
                        DownloadRow(progress: d)
                    }
                    IndexRow(flow: flow)
                }
                if flow.stalled {
                    Section {
                        Button("Restart Downloads", systemImage: Symbols.retry, action: flow.restartDownloads)
                    } footer: {
                        Text("Downloads not moving? Restarting keeps the bytes already on the \(Platform.deviceNoun).")
                    }
                }
                if !flow.failed.isEmpty {
                    Section {
                        Button("Try Again", systemImage: Symbols.retry, action: flow.retry)
                        if flow.failed.contains(where: \.storage) && flow.package != .essential {
                            Button("Choose a Smaller Package", systemImage: "arrow.down.right.and.arrow.up.left", action: flow.smallerPackage)
                        }
                    } footer: {
                        if let error = flow.failed.first?.error { Text(error) }
                    }
                }
                if flow.indexPhase == .error {
                    Section {
                        Button("Try Again", systemImage: Symbols.retry, action: flow.retryIndex)
                    } footer: {
                        Text(flow.indexError ?? "")
                    }
                }
            }
        }
        .groupedListStyle()
        .readableWidth()
        // The header is the first row: no extra list margin between it and the navigation bar.
        .contentMargins(.top, 0, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            if flow.finished {
                SetupBottomButton(title: "Open BOAR", action: model.finishSetup)
            }
        }
        .onChange(of: flow.finished) { _, done in
            if done { AccessibilityNotification.Announcement(String(localized: "Setup finished. BOAR is ready.")).post() }
        }
        // On the list, not inside the unfinished branch: the tour stays open while setup finishes under it.
        .sheet(isPresented: $touring) {
            if let services = model.services { SetupTour(services: services, flow: flow) }
        }
        #if DEBUG
        .task { if DebugLaunch.screen == "setup-tour" { touring = true } }
        #endif
    }

    private func openTour() {
        touring = true
    }
}
