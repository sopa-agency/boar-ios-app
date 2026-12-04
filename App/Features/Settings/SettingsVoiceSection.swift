import BoarAppleAI
import SwiftUI

/// Language and voice (android: one section): the language follows the system, so this carries only a note about it; then
/// dictation in the chat, the speech engine as a read-only row (android f5cc85bd: the status on the right, where the audio
/// goes in the note), and the one-time English speech model download when iOS needs it.
struct SettingsVoiceSection: View {
    let bridge: SettingsBridge
    @State private var state: VoiceAssetState?
    @State private var installing: Double?
    @State private var error: String?

    var body: some View {
        Section {
            Toggle(isOn: bridge.binding({ $0.voiceInputEnabled && state != .unsupported }, { $0.voiceInputEnabled = $1 })) {
                SettingsLabel("Dictation", symbol: Symbols.voice)
            }
                .disabled(state == .unsupported)
            SettingsActionRow("Speech-to-Text Engine", note: state == .unsupported
                              ? Text("Dictation isn't available on this \(Platform.deviceNoun).")
                              : Text("Audio stays on the \(Platform.deviceNoun). Listens in the app's language.")) {
                Text(state == .unsupported ? "Unavailable" : "On Device")
                    .foregroundStyle(.boar(state == .unsupported ? .muted : .success))
            }
            if state == .downloadable || state == .downloading {
                HStack {
                    VStack(alignment: .leading) {
                        Text("English Speech Model")
                        Text(installing == nil && state == .downloadable ? "Needed once for dictation" : "Downloading…")
                            .font(.boar("ui.subtext"))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let installing {
                        ProgressView(value: installing)
                            .progressViewStyle(.circular)
                            .accessibilityLabel("Downloading the speech model")
                    } else if state == .downloadable {
                        Button("Download", icon: Symbols.download, action: install)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .font(.title2)
                    } else {
                        ProgressView()
                    }
                }
            }
        } header: {
            BoarHeader {
                Text("Language & Voice")
            }
        } footer: {
            BoarFooter {
                VStack(alignment: .leading) {
                    Text("BOAR's language follows the one set for it in your \(Platform.deviceNoun)'s Settings.")
                    if let error {
                        Text(error).foregroundStyle(.boar(.danger))
                    }
                }
            }
        }
        .task { state = await Dictation.assetState() }
    }

    private func install() {
        installing = 0
        error = nil
        Task {
            do {
                try await Dictation.installAssets { p in Task { @MainActor in installing = p } }
            } catch {
                self.error = error.localizedDescription
            }
            installing = nil
            state = await Dictation.assetState()
        }
    }
}
