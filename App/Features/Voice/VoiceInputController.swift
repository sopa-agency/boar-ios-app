import BoarAppleAI
import BoarCore
import Foundation
import Observation

/// What the chat gives the mic to make it an open mic (android `MicButton`'s `onVoiceSend`, adam Dec 3: "keep mic open").
struct OpenMic {
    /// A question the mic heard: asks it, or queues it while BOAR answers.
    let send: @MainActor (String) -> Void
    /// The field's text now, to tell what the user typed or sent from what the mic wrote.
    let currentText: @MainActor () -> String
}

/// Dictation in the composer (android `VoiceInput`): SpeechAnalyzer's on-device English transcriber, so the audio
/// stays on the iPhone. The live text replaces what was dictated so far after whatever was typed before the mic.
///
/// With an `OpenMic` (the chat) the mic stays on until tapped: at each pause what was said goes (`VoiceStop.readyToSend`:
/// three words or more; fewer wait in the field for the next pause and join it) after `VoiceStop.sendHoldMs`, speaking
/// again cancels that send, "erase" and "stop" said alone are commands, and a minute of silence closes the mic.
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
    /// The same, for the fallback a failed start queues: it doesn't listen after a stop or over a newer start (android VoiceStop.Sessions).
    @ObservationIgnored private var sessions = VoiceStop.Sessions()
    /// The app's language id ("en", "pt", nil for System): dictation listens in it (android VoiceInput.languageTag).
    @ObservationIgnored var languageId: @MainActor () -> String? = { nil }
    /// A dictation ended with words heard (Boar Avatars counts voice input, android VoiceInput.onResults).
    @ObservationIgnored var onRecognized: (@MainActor () -> Void)?

    // The open mic (android MicButton). `before` is the text the mic builds on: the draft typed before it, then each question
    // heard and still waiting; the recognizer's own words come after it.
    @ObservationIgnored private var open: OpenMic?
    @ObservationIgnored private var show: @MainActor (String) -> Void = { _ in }
    @ObservationIgnored private var before = ""
    /// A recognized question waits to be sent (its timer may be paused by a partial); only that is ever sent on its own,
    /// never a draft typed before the mic opened (CodeRabbit, PR #155).
    @ObservationIgnored private var pending = false
    /// What this recognition session finalized so far: the transcript it reports starts with it.
    @ObservationIgnored private var consumed = ""
    @ObservationIgnored private var sendTask: Task<Void, Never>?
    /// The stop typing asked for: the open mic listens again only once it is over, so the transcriber isn't still running.
    @ObservationIgnored private var stopTask: Task<Void, Never>?
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    @ObservationIgnored private var lastHeardMs = 0
    /// Typing pauses the recognizer until this moment; its words in the meantime belong to what the typed text replaced.
    @ObservationIgnored private var holdUntil = ContinuousClock.now
    @ObservationIgnored private var pausedForTyping = false
    /// The open mic is starting its next session: the state still says listening, but there is nothing yet to stop.
    @ObservationIgnored private var relistening = false
    private static let log = BoarLog.logger("voice")

    /// This iPhone has the on-device transcriber (iOS 26 SpeechTranscriber).
    static var supported: Bool { Dictation.isAvailable }

    var active: Bool { state != .idle }

    /// The mic is on and sends what it hears (the chat's open mic).
    var isOpenMic: Bool { open != nil && active }

    private static func nowMs() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

    /// Starts listening; `onText` gets the composer's whole new text (the text before the mic plus the transcript).
    func start(prefix: String, openMic: OpenMic? = nil, onText: @escaping @MainActor (String) -> Void) {
        guard state == .idle else { return }
        error = nil
        state = .preparing
        let base = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        open = openMic
        show = onText
        before = base
        pending = false
        consumed = ""
        pausedForTyping = false
        relistening = false
        holdUntil = .now
        lastHeardMs = Self.nowMs()
        guard #available(iOS 26.0, macOS 26.0, *) else {
            error = Self.message(VoiceTranscriberError.speechUnavailable)
            state = .idle
            open = nil
            return
        }
        if openMic != nil { watchIdle() }
        let voice = (transcriber as? VoiceTranscriber) ?? VoiceTranscriber()
        transcriber = voice
        // Tap, tap, tap: the cancelled start may still be inside the transcriber. The new one waits for it and for its
        // teardown, so it neither finds the transcriber "running" nor has its microphone turned off (review of #79).
        let previous = task, cleanup = teardown
        run += 1
        let current = run
        let session = sessions.next()
        // The device's own variant when it speaks the app's language, else en-US / pt-BR; nil (System) is the device's own.
        var asked = VoiceStop.recognizerLanguage(languageId(), phoneTag: VoiceTranscriber.deviceTag)
        task = Task {
            await previous?.value
            await cleanup?.value
            // Words were heard, whether the dictation was stopped or cut short by sending.
            var heard = false
            retry: while true {
            VoiceTranscriber.setLanguage(asked)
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
                let restarted = relistening
                relistening = false
                // A stop (a tap, the idle watch, a send) or a newer start came in while the microphone was starting: it stays
                // off, instead of the state going back to listening over the stop (review of #86, as #78 for the first start).
                guard sessions.isCurrent(session), !Task.isCancelled else {
                    await voice.cancel()
                    break retry
                }
                state = .listening
                // Typed while the open mic was starting again: this session starts over too, once typing stops.
                if restarted, open != nil, ContinuousClock.now < holdUntil {
                    pausedForTyping = true
                    stopTask = Task { await voice.stop() }
                }
                for try await update in updates {
                    let spoken = update.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if open == nil {
                        if !spoken.isEmpty { heard = true }
                        onText(base.isEmpty ? spoken : spoken.isEmpty ? base : "\(base) \(spoken)")
                    } else if hear(update) {
                        heard = true
                    }
                }
                // The open mic doesn't end with the session (the recognizer closed it, or typing paused it): it listens again,
                // once the pause after typing is over (android onEnd: keepListening(null), RELISTEN_DELAY_MS, RESTART_AFTER_TYPING_MS).
                if open != nil, sessions.isCurrent(session), !Task.isCancelled, state == .listening {
                    if ContinuousClock.now >= holdUntil {
                        // No final words this time: the partial goes, and a question that was waiting, whose timer that partial
                        // paused, waits again.
                        show(before)
                        if pending && sendTask == nil { schedule() }
                    }
                    repeat {
                        let wait = max(holdUntil - .now, .milliseconds(VoiceStop.relistenDelayMs))
                        try await Task.sleep(for: wait)
                    } while ContinuousClock.now < holdUntil
                    // The stop typing asked for may still be finalizing: starting before it ends would find the transcriber running.
                    await stopTask?.value
                    stopTask = nil
                    pausedForTyping = false
                    consumed = ""
                    if sessions.isCurrent(session), state == .listening {
                        relistening = true
                        continue retry
                    }
                }
            } catch is CancellationError {
                relistening = false
            } catch {
                relistening = false
                Self.log.error("dictation: \(String(describing: error), privacy: .public) (language \(asked ?? "device's", privacy: .public))")
                // Whatever failed, the next tap starts clean instead of finding the transcriber still "running".
                await voice.cancel()
                // No speech pack for the app's language: once more in the device's own, after the first session has closed. Only if
                // no stop or newer start came in meanwhile (android: the retry was posted 500 ms later and finish() had cleared it).
                if VoiceStop.retryInPhoneLanguage(Self.code(error), askedLanguage: asked != nil) {
                    asked = nil
                    try? await Task.sleep(for: .milliseconds(VoiceStop.retryDelayMs))
                    if sessions.isCurrent(session), !Task.isCancelled { state = .preparing; continue retry }
                    break retry
                }
                // A cancelled start failing late says nothing over the dictation that replaced it (review of #79).
                if run == current { self.error = Self.message(error) }
            }
            break retry
            }
            if heard { onRecognized?() }
            if run == current {
                state = .idle
                closeOpenMic()
            }
        }
    }

    /// One update of the open mic (android MicButton's onPartial and onResult). Returns whether it brought words.
    private func hear(_ update: VoiceTranscriptUpdate) -> Bool {
        // Typing paused the recognizer: what it still says, however late its last final comes, belongs to words the typed
        // text replaced.
        guard !pausedForTyping, ContinuousClock.now >= holdUntil, open != nil else { return false }
        let whole = update.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let said = (consumed.isEmpty || !whole.hasPrefix(consumed) ? whole : String(whole.dropFirst(consumed.count)))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        switch update {
        case .partial:
            if said.isEmpty {
                // A guess revised to nothing is no words: a send it paused comes back.
                if pending && sendTask == nil { schedule() }
            } else {
                sendTask?.cancel()
                sendTask = nil
                lastHeardMs = Self.nowMs()
            }
            show(Self.join(before, said))
        case .final:
            consumed = whole
            // An empty final result is no result (CodeRabbit, PR #155): the partial goes, and a send that partial paused comes
            // back (android onEnd: show(before); if (pending) schedule()).
            if said.isEmpty {
                show(before)
                if pending && sendTask == nil { schedule() }
                return false
            }
            lastHeardMs = Self.nowMs()
            // Said alone at a pause: "erase" clears what waits to be sent, "stop" closes the mic (what waits stays).
            switch VoiceStop.command(said) {
            case .erase?:
                cancelSend()
                before = ""
                show("")
                return true
            case .stop?:
                cancelSend()
                show(before)
                stop()
                return true
            case nil:
                break
            }
            before = Self.join(before, said)
            show(before)
            if VoiceStop.readyToSend(before) { schedule() }
        }
        return true
    }

    private static func join(_ a: String, _ b: String) -> String {
        [a, b].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: " ")
    }

    private func cancelSend() {
        sendTask?.cancel()
        sendTask = nil
        pending = false
    }

    /// The send waits `VoiceStop.sendHoldMs` after a pause; words in the meantime pause it and join the question.
    private func schedule() {
        sendTask?.cancel()
        pending = true
        sendTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(VoiceStop.sendHoldMs))
            guard !Task.isCancelled else { return }
            self?.sendWaiting()
        }
    }

    private func sendWaiting() {
        sendTask = nil
        guard let open else { return }
        let all = before
        pending = false
        // The user sent it with the button, or edited it, while the send waited: their input wins, nothing goes twice.
        let now = open.currentText()
        if now.trimmingCharacters(in: .whitespacesAndNewlines) != all.trimmingCharacters(in: .whitespacesAndNewlines) {
            // android: micEdit.trimEnd()
            before = String(now.reversed().drop(while: \.isWhitespace).reversed())
            return
        }
        if VoiceStop.readyToSend(all) {
            before = ""
            show("")
            open.send(all)
        }
    }

    /// The user typed in the field while the mic listens (android `edits`, CodeRabbit PR #155): their text replaces what
    /// waits, its send is off (they send it with the button), and recognition starts over once typing stops, so earlier
    /// words aren't repeated. Send with the button calls it with an empty text, so a question already sent never joins
    /// the next words.
    func typed(_ text: String) {
        guard open != nil, active else { return }
        cancelSend()
        before = text.trimmingCharacters(in: .whitespacesAndNewlines)
        holdUntil = .now + .milliseconds(VoiceStop.restartAfterTypingMs)
        if state == .listening, !pausedForTyping, !relistening, #available(iOS 26.0, macOS 26.0, *), let voice = transcriber as? VoiceTranscriber {
            pausedForTyping = true
            stopTask = Task { await voice.stop() }
        }
    }

    /// A message left the field (Send, Return, a tapped suggestion): the open mic goes on listening with an empty field;
    /// plain dictation ends.
    func fieldSent() {
        if open != nil, active { typed("") } else { cancel() }
    }

    /// A minute without a word closes the open mic (android idleOff, adam Dec 3: "after 1 min no audio, turn off mic").
    private func watchIdle() {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard let self, !Task.isCancelled else { return }
                if VoiceStop.idleOff(lastHeardMs: lastHeardMs, nowMs: Self.nowMs()) {
                    error = Self.line(VoiceStop.speechTimeout)
                    stop()
                    return
                }
            }
        }
    }

    /// The open mic is over: nothing waits to be sent on its own any more (what is in the field stays there).
    private func closeOpenMic() {
        cancelSend()
        idleTask?.cancel()
        idleTask = nil
        open = nil
        pausedForTyping = false
    }

    /// Ends the dictation; the last words are finalized into the text.
    func stop() {
        sessions.next()
        // Still preparing, nothing heard yet: a second tap means "never mind". stop() found nothing to stop then, and the
        // microphone came on anyway once the start finished (review of #78). cancel() ends the start (it checks).
        // The open mic starting its next session has nothing to stop yet either: cancel() ends the start.
        guard state == .listening, !relistening else {
            if relistening || state == .preparing { cancel() } else if case .installing = state { cancel() }
            return
        }
        state = .finishing
        guard #available(iOS 26.0, macOS 26.0, *), let voice = transcriber as? VoiceTranscriber else { state = .idle; return }
        Task { await voice.stop() }
    }

    /// Stops at once (the message is being sent, or the app left the foreground).
    func cancel() {
        sessions.next()
        closeOpenMic()
        guard active else { return }
        task?.cancel()
        if #available(iOS 26.0, macOS 26.0, *), let voice = transcriber as? VoiceTranscriber {
            teardown = Task { await voice.cancel() }
        }
        state = .idle
    }

    /// What SpeechAnalyzer threw, as the Android recognizer error number `VoiceStop` knows.
    static func code(_ error: Error) -> Int {
        switch error as? VoiceTranscriberError {
        case .microphonePermissionDenied?: VoiceStop.insufficientPermissions
        case .unsupportedLocale?, .assetsUnavailable?: VoiceStop.languageUnavailable
        case .noCompatibleAudioFormat?: VoiceStop.audio
        case .alreadyRunning?: VoiceStop.recognizerBusy
        // On-device dictation missing altogether, or the recognizer's own error: reported as an error number.
        case .speechUnavailable?: VoiceStop.languageNotSupported
        case nil: (error as NSError).code
        }
    }

    /// The line for a stop (android VoiceStop.noteKey): why it stopped, not just that the mic went off.
    private static func message(_ error: Error) -> String {
        if case .speechUnavailable? = error as? VoiceTranscriberError {
            return String(localized: "On-device dictation isn't available on this \(Platform.deviceNoun).")
        }
        return line(code(error))
    }

    private static func line(_ code: Int) -> String {
        switch VoiceStop.note(code) {
        case .heardNothing?: return String(localized: "Didn't hear anything. Tap the mic and speak.")
        case .permission?: return String(localized: "BOAR needs the microphone for dictation. Allow it in Settings → Privacy & Security → Microphone.")
        case .language?: return String(localized: "No speech pack for this language on this \(Platform.deviceNoun). Add one in Settings → General → Keyboard → Dictation, or try again when online.")
        case .audio?: return String(localized: "The microphone didn't work. Another app may be using it.")
        case .busy?: return String(localized: "The speech recognizer is busy. Try again in a moment.")
        case .other(let code)?: return String(localized: "Dictation stopped (error \(code)). Tap the mic to try again.")
        case nil: return String(localized: "Dictation stopped unexpectedly. Tap the microphone to try again.")
        }
    }
}
