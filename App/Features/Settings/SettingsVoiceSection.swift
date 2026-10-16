import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

struct SettingsVoiceSection: View {
    let bridge: SettingsBridge
    @State private var state: VoiceTranscriber.AssetState?
    @State private var installing: Double?
    @State private var error: String?

    var body: some View {
        Section {
            Toggle(isOn: bridge.binding({ $0.voiceInputEnabled }, { $0.voiceInputEnabled = $1 })) {
                Text("Voice Input")
                Text("Shows the microphone in the chat to dictate questions.")
            }
            LabeledContent("Speech Engine") {
                switch state {
                case nil: ProgressView()
                case .installed?: Text("On device (English)")
                case .downloadable?: Text("Needs a one-time download")
                case .downloading?: Text("Downloading…")
                case .unsupported?: Text("Unavailable on this iPhone")
                }
            }
            if state == .downloadable || state == .downloading {
                if let installing {
                    ProgressView(value: installing) { Text("Downloading the English speech model…") }
                } else {
                    Button("Download the English Speech Model", systemImage: "arrow.down.circle") { install() }
                }
            }
            if let error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("Voice Input")
        } footer: {
            Text("Dictation runs with Apple's on-device speech recognizer: the audio never leaves this iPhone.")
        }
        .task { state = await VoiceTranscriber.assetState() }
    }

    private func install() {
        installing = 0
        error = nil
        Task {
            do {
                try await VoiceTranscriber.installAssets { p in Task { @MainActor in installing = p } }
            } catch {
                self.error = error.localizedDescription
            }
            installing = nil
            state = await VoiceTranscriber.assetState()
        }
    }
}
