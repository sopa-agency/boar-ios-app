import BoarAppleAI
import BoarCore
import Foundation
import Observation

/// Dictation in the composer (android `VoiceInput`): SpeechAnalyzer's on-device English transcriber, so the audio
/// stays on the iPhone. The live text replaces what was dictated so far after whatever was typed before the mic.
@MainActor
@Observable
final class VoiceInputController {
    enum State: Equatable {
        case idle
        case preparing
        /// The English speech model is downloading (once, from Apple), 0…1.
        case installing(Double)
        case listening
        case finishing
    }

    private(set) var state: State = .idle
    var error: String?

    /// A `VoiceTranscriber` once dictation starts (iOS 26 and later only).
    @ObservationIgnored private var transcriber: AnyObject?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// The transcriber's teardown after a cancel, still running when the next tap starts a dictation.
    @ObservationIgnored private var teardown: Task<Void, Never>?
    /// Which dictation is current: a cancelled one finishing late leaves the state of the next alone.
    @ObservationIgnored private var run = 0
    /// A dictation ended with words heard (Boar Avatars counts voice input, android VoiceInput.onResults).
    @ObservationIgnored var onRecognized: (@MainActor () -> Void)?
    private static let log = BoarLog.logger("voice")

    /// This iPhone has the on-device transcriber (iOS 26 SpeechTranscriber).
    static var supported: Bool { Dictation.isAvailable }

    var active: Bool { state != .idle }

    /// Starts listening; `onText` gets the composer's whole new text (the text before the mic plus the transcript).
    func start(prefix: String, onText: @escaping @MainActor (String) -> Void) {
        guard state == .idle else { return }
        error = nil
        state = .preparing
        let base = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard #available(iOS 26.0, macOS 26.0, *) else {
            error = Self.message(VoiceTranscriberError.speechUnavailable)
            state = .idle
            return
        }
        let voice = (transcriber as? VoiceTranscriber) ?? VoiceTranscriber()
        transcriber = voice
        // Tap, tap, tap: the cancelled start may still be inside the transcriber. The new one waits for it and for its
        // teardown, so it neither finds the transcriber "running" nor has its microphone turned off (review of #79).
        let previous = task, cleanup = teardown
        run += 1
        let current = run
        task = Task {
            await previous?.value
            await cleanup?.value
            // Words were heard, whether the dictation was stopped or cut short by sending.
            var heard = false
            do {
                try Task.checkCancellation()
                switch await VoiceTranscriber.assetState() {
                case .unsupported:
                    throw VoiceTranscriberError.speechUnavailable
                case .downloadable, .downloading:
                    state = .installing(0)
                    try await VoiceTranscriber.installAssets { p in Task { @MainActor in if case .installing = self.state { self.state = .installing(p) } } }
                case .installed:
                    break
                }
                try Task.checkCancellation()
                let updates = try await voice.startMicrophone()
                state = .listening
                for try await update in updates {
                    let spoken = update.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !spoken.isEmpty { heard = true }
                    onText(base.isEmpty ? spoken : spoken.isEmpty ? base : "\(base) \(spoken)")
                }
            } catch is CancellationError {
            } catch {
                Self.log.error("dictation: \(String(describing: error), privacy: .public)")
                // A cancelled start failing late says nothing over the dictation that replaced it (review of #79).
                if run == current { self.error = Self.message(error) }
                // Whatever failed, the next tap starts clean instead of finding the transcriber still "running".
                await voice.cancel()
            }
            if heard { onRecognized?() }
            if run == current { state = .idle }
        }
    }

    /// Ends the dictation; the last words are finalized into the text.
    func stop() {
        // Still preparing, nothing heard yet: a second tap means "never mind". stop() found nothing to stop then, and the
        // microphone came on anyway once the start finished (review of #78). cancel() ends the start (it checks).
        guard state == .listening else {
            if state == .preparing { cancel() } else if case .installing = state { cancel() }
            return
        }
        state = .finishing
        guard #available(iOS 26.0, macOS 26.0, *), let voice = transcriber as? VoiceTranscriber else { state = .idle; return }
        Task { await voice.stop() }
    }

    /// Stops at once (the message is being sent, or the app left the foreground).
    func cancel() {
        guard active else { return }
        task?.cancel()
        if #available(iOS 26.0, macOS 26.0, *), let voice = transcriber as? VoiceTranscriber {
            teardown = Task { await voice.cancel() }
        }
        state = .idle
    }

    private static func message(_ error: Error) -> String {
        switch error as? VoiceTranscriberError {
        case .microphonePermissionDenied?: String(localized: "BOAR needs the microphone for dictation. Allow it in Settings → Privacy & Security → Microphone.")
        case .speechUnavailable?, .unsupportedLocale?: String(localized: "On-device dictation isn't available on this \(Platform.deviceNoun).")
        case .assetsUnavailable?: String(localized: "The English speech model couldn't be downloaded. Try again when online.")
        // The rest (no audio format, already running, the recognizer's own errors) read as "error 5" to the user.
        default: String(localized: "Dictation stopped unexpectedly. Tap the microphone to try again.")
        }
    }
}
