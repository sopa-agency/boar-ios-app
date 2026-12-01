import BoarCore
import SwiftUI

/// BOAR Simple's setup, on one screen: a promise and a button. Get Started picks the answer model the setup recommends
/// for this iPhone's memory and the default library (the Essentials package), downloads them, builds the search index and
/// opens the chat. While that runs the same screen shows one progress bar; nothing is asked.
struct SimpleOnboardingView: View {
    let flow: SetupFlow
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.palette) private var palette

    /// The download has started (or an earlier run of it is being resumed).
    private var started: Bool { flow.step == .install || !flow.downloads.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            VStack(spacing: 20) {
                Image(decorative: "Brand/mascot")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 120, height: 120)
                    .clipShape(.rect(cornerRadius: 28))
                Text("BOAR answers offline. Nothing leaves your \(Platform.deviceNoun).")
                    .font(.boarDisplay(size: 32, relativeTo: .largeTitle))
                    .boarDisplayLines()
                    .lineSpacing(4)
                    .foregroundStyle(Color(palette.textHeading))
                    .multilineTextAlignment(.center)
                if !started {
                    Text("Ask a question and get an answer with sources, even with no signal.")
                        .boarText("ui.bodyLg")
                        .foregroundStyle(Color(palette.textSecondary))
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 28)
            Spacer(minLength: 24)
            if started { progress } else { start }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(palette.bgTerminal).ignoresSafeArea())
        // Downloads go fastest with BOAR open: keep the screen on while they run.
        .onAppear { Platform.keepAwake(true) }
        .onDisappear { Platform.keepAwake(false) }
        .onChange(of: scenePhase) { _, phase in if phase == .active { flow.onForeground() } }
        // The library is ready: open the chat.
        .onChange(of: flow.finished, initial: true) { _, done in if done { model.finishSetup() } }
    }

    private func bigButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.boarProminent)
        .controlSize(.large)
        .padding(.horizontal, 20)
    }

    /// Download Now from the chat reopens this screen over the app (`setupFromApp`): when the download or the library
    /// fails (offline, no space) the chats stay one tap away, as SetupView's Back to the App does in the full app. Only
    /// once the job has ended: like the full app, never while a download runs.
    @ViewBuilder private var backToTheApp: some View {
        if model.setupFromApp {
            Button("Back to the App", action: model.finishSetup)
                .buttonStyle(.borderless)
                .font(.subheadline)
        }
    }

    // MARK: before the download

    private var start: some View {
        VStack(spacing: 10) {
            if let shortfall = shortfallBytes {
                // Not enough room: say how much is needed before a download that would only be refused.
                Label("BOAR needs about \(ByteCountFormatter.string(fromByteCount: shortfall, countStyle: .file)) more free space. Free some space on your \(Platform.deviceNoun), then check again.",
                      systemImage: "exclamationmark.triangle")
                    .boarText("ui.subtext")
                    .foregroundStyle(.boar(.danger))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                bigButton("Check Again", action: flow.refreshPlans)
            } else {
                bigButton("Get started", action: begin)
            }
            if shortfallBytes == nil, let bytes = downloadBytes {
                Text("Downloads about \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) once. Use Wi‑Fi.")
                    .boarText("ui.subtext")
                    .foregroundStyle(Color(palette.textMuted))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
        }
        .padding(.bottom, 8)
    }

    /// What the default package still has to download, once the plans are known.
    private var downloadBytes: Int64? {
        flow.plans.first { $0.package == .essential }.map(\.downloadBytes).flatMap { $0 > 0 ? $0 : nil }
    }

    /// What is missing from the free space for the default package, when the plans say it doesn't fit.
    private var shortfallBytes: Int64? {
        flow.plans.first { $0.package == .essential }.map(\.shortfallBytes).flatMap { $0 > 0 ? $0 : nil }
    }

    private func begin() {
        flow.choosePackage(.essential)
        flow.install()
    }

    // MARK: while it downloads

    @ViewBuilder private var progress: some View {
        VStack(spacing: 14) {
            if let failure = flow.failed.first {
                Label(failure.error ?? "", systemImage: "exclamationmark.triangle")
                    .boarText("ui.subtext")
                    .foregroundStyle(.boar(.danger))
                    .multilineTextAlignment(.center)
                bigButton("Try Again", action: flow.retry)
                backToTheApp
            } else if let error = flow.indexError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .boarText("ui.subtext")
                    .foregroundStyle(.boar(.danger))
                    .multilineTextAlignment(.center)
                // The library step can fail for a file that went missing (the search model): Try Again checks the files
                // again, downloads what is not there and builds the library, where retryIndex would only repeat the failure.
                bigButton("Try Again", action: flow.retry)
                backToTheApp
            } else {
                ProgressView(value: fraction)
                    .tint(Color(palette.textAccentEmerald))
                Text(status)
                    .boarText("ui.subtext")
                    .foregroundStyle(Color(palette.textSecondary))
                    .monospacedDigit()
                if flow.stalled {
                    Button("Restart Downloads", action: flow.restartDownloads)
                        .buttonStyle(.bordered)
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 32)
    }

    private var downloading: Bool { !flow.allPresent }

    private var fraction: Double {
        if downloading { return flow.totalBytes > 0 ? Double(flow.doneBytes) / Double(flow.totalBytes) : 0 }
        return flow.indexTotal > 0 ? Double(flow.indexDone) / Double(flow.indexTotal) : 0
    }

    private var status: String {
        if downloading {
            let done = ByteCountFormatter.string(fromByteCount: flow.doneBytes, countStyle: .file)
            let total = ByteCountFormatter.string(fromByteCount: flow.totalBytes, countStyle: .file)
            return String(localized: "Getting BOAR ready: \(done) of \(total)")
        }
        return String(localized: "Almost there: preparing the library")
    }
}
