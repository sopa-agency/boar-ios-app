import Testing

/// Android's VoiceOpenMicTest (the wiring cases), FinalGateTest's and MessageQueueWiringTest's Send-with-the-button cases:
/// the chat's open mic (adam, Dec 3: "the mic closes and the input is not sent"). Android reads PromptBar.kt's MicButton;
/// here the same rules are read from `VoiceInputController`, `VoiceButton`, `Composer` and `ChatView`, since the app
/// target has no unit-test host. The pure rules (three words, commands, idle, keep listening) are real tests in
/// `VoiceStopTests`. Differences: SpeechAnalyzer's session doesn't end at each pause, so the mic reports finals through one
/// session and starts a new one only after typing or when the recognizer closes it.
@Suite struct VoiceOpenMicWiringTests {
    private let controller = (try? AppSource.text("App/Features/Voice/VoiceInputController.swift")) ?? ""
    private let button = (try? AppSource.text("App/Features/Chat/VoiceButton.swift")) ?? ""
    private let composer = (try? AppSource.text("App/Features/Chat/Composer.swift")) ?? ""
    private let chat = (try? AppSource.text("App/Features/Chat/ChatView.swift")) ?? ""

    @Test func theMicObeysTheCommandsBeforeAnythingIsSent() throws {
        let final = try AppSource.slice(controller, after: "case .final:", before: "if VoiceStop.readyToSend(before) { schedule() }")
        #expect(final.contains("switch VoiceStop.command(said)"))
        #expect(final.contains("case .erase?:\n                cancelSend()\n                before = \"\"\n                show(\"\")"))
        #expect(final.contains("case .stop?:\n                cancelSend()\n                show(before)\n                stop()"))
    }

    @Test func aMinuteWithoutAWordClosesTheOpenMic() throws {
        #expect(controller.contains("if VoiceStop.idleOff(lastHeardMs: lastHeardMs, nowMs: Self.nowMs())"))
        #expect(controller.contains("lastHeardMs = Self.nowMs()"))
    }

    @Test func theSendWaitsAfterAPauseAndSpeakingAgainCancelsIt() throws {
        #expect(controller.contains("try? await Task.sleep(for: .milliseconds(VoiceStop.sendHoldMs))"))
        let partial = try AppSource.slice(controller, after: "case .partial:", before: "case .final:")
        #expect(partial.contains("sendTask?.cancel()") && partial.contains("lastHeardMs = Self.nowMs()"))
        #expect(partial.contains("show(Self.join(before, said))"))
    }

    @Test func aQuestionSentWithTheButtonIsNotSentAgainACancelledSendComesBackAfterSilence() throws {
        let send = try AppSource.slice(controller, after: "private func sendWaiting() {", before: "\n    }\n")
        #expect(send.contains("if now.trimmingCharacters(in: .whitespacesAndNewlines) != all.trimmingCharacters(in: .whitespacesAndNewlines) {"))
        #expect(send.contains("before = String(now.reversed().drop(while: \\.isWhitespace).reversed())\n            return"))
        // A session that ends with no final words restores the field and restarts only a recognized question's timer.
        let end = try AppSource.slice(controller, after: "// No final words this time", before: "repeat {")
        #expect(end.contains("show(before)") && end.contains("if pending && sendTask == nil { schedule() }"))
        // A guess revised to nothing brings a paused send back.
        let partial = try AppSource.slice(controller, after: "case .partial:", before: "case .final:")
        #expect(partial.contains("if pending && sendTask == nil { schedule() }"))
    }

    @Test func aDraftTypedBeforeTheMicOpenedIsNeverSentOnItsOwnEditsWhileListeningAreKept() throws {
        let start = try AppSource.slice(controller, after: "func start(prefix: String, openMic: OpenMic? = nil", before: "task = Task {")
        #expect(start.contains("pending = false") && start.contains("before = base"))
        // Only schedule() marks a question as waiting: its definition, a recognized final, a send a partial paused.
        #expect(controller.contains("pending = true"))
        #expect(controller.components(separatedBy: "pending = true").count - 1 == 1)
        #expect(controller.contains("if VoiceStop.readyToSend(before) { schedule() }"))
        // An empty final result is no result: the partial goes and a send that partial paused comes back.
        let final = try AppSource.slice(controller, after: "case .final:", before: "VoiceStop.command(said)")
        #expect(final.contains("if said.isEmpty {\n                show(before)\n                if pending && sendTask == nil { schedule() }\n                return false"))
        // Typing reaches the mic from the field: it replaces what waits, cancels its send, and recognition starts over.
        #expect(composer.contains("Binding(get: { text }, set: { text = $0; voice?.typed($0) })"))
        let typed = try AppSource.slice(controller, after: "func typed(_ text: String) {", before: "\n    }\n")
        #expect(typed.contains("cancelSend()") && typed.contains("before = text.trimmingCharacters(in: .whitespacesAndNewlines)"))
        #expect(typed.contains("holdUntil = .now + .milliseconds(VoiceStop.restartAfterTypingMs)") && typed.contains("stopTask = Task { await voice.stop() }"))
        // The mic listens again only once that stop is over, and nothing the stopped session still says joins the field.
        #expect(controller.contains("await stopTask?.value"))
        #expect(controller.contains("guard !pausedForTyping, ContinuousClock.now >= holdUntil, open != nil else { return false }"))
        // The pause's restart and typing's restart are one wait, so typing pushes back a pending restart (CodeRabbit, PR #155).
        let again = try AppSource.slice(controller, after: "repeat {", before: "} while ContinuousClock.now < holdUntil")
        #expect(again.contains("max(holdUntil - .now, .milliseconds(VoiceStop.relistenDelayMs))"))
    }

    @Test func leavingTheChatOrTurningVoiceOffClosesTheMic() throws {
        // android PromptBar: DisposableEffect { onDispose { ...; voice.stop() } } (review of #86).
        #expect(chat.contains(".onDisappear { voice.cancel() }"))
        #expect(chat.contains(".onChange(of: voiceOn) { _, on in\n            if !on { voice.cancel() }"))
    }

    @Test func aStopWhileTheOpenMicStartsAgainKeepsItOff() throws {
        // The state still says listening while the next session starts: a tap, the idle watch or a send cancels the start,
        // the start checks it is still current before listening, and typing then starts it over (review of #86).
        let afterStart = try AppSource.slice(controller, after: "let updates = try await voice.startMicrophone()", before: "for try await update in updates")
        #expect(afterStart.contains("guard sessions.isCurrent(session), !Task.isCancelled else {\n                    await voice.cancel()\n                    break retry"))
        #expect(afterStart.contains("if restarted, open != nil, ContinuousClock.now < holdUntil {"))
        #expect(controller.contains("relistening = true\n                        continue retry"))
        #expect(controller.contains("guard state == .listening, !relistening else {\n            if relistening || state == .preparing { cancel() }"))
        #expect(controller.contains("if state == .listening, !pausedForTyping, !relistening, #available"))
    }

    @Test func sendStaysBesideTheOpenMicWhenTheFieldHasText() throws {
        // android: Send is always there; the open mic with text in the field moves beside it.
        #expect(composer.contains("if voice.isOpenMic { return !hasText }"))
        #expect(composer.contains("return answering || (voice.isOpenMic && hasText)"))
    }

    @Test func sendWithTheButtonTellsTheOpenMic() throws {
        // Send empties the field the same way, so a question already sent never joins the next words.
        #expect(composer.contains("voice?.fieldSent()\n        onSend()\n        resting = true"))
        #expect(controller.contains("func fieldSent() {\n        if open != nil, active { typed(\"\") } else { cancel() }"))
        let send = try AppSource.slice(chat, after: "private func send(_ text: String) {", before: "\n    }")
        #expect(send.contains("voice.fieldSent()") && !send.contains("voice.cancel()"))
    }

    @Test func theChatsMicSendsAtEachPauseAndStaysUsableWhileBoarAnswers() throws {
        #expect(button.contains("var onVoiceSend: (@MainActor (String) -> Void)?"))
        #expect(button.contains("voice.start(prefix: text, openMic: open)"))
        #expect(composer.contains("var onVoiceSend: (@MainActor (String) -> Void)? = nil"))
        #expect(composer.contains("if micBesideButton, let voice {"))
        // The questions go to the queue while BOAR answers: the chat's own send decides (the view only holds them while
        // setup is pending, as a typed question waits).
        #expect(chat.contains("onVoiceSend: voiceSend"))
        #expect(chat.contains("} else {\n            chat.send(text)"))
        #expect(controller.contains("open.send(all)"))
    }

    @Test func plainDictationIsUnchangedWithoutAnOpenMic() throws {
        #expect(controller.contains("if open == nil {\n                        if !spoken.isEmpty { heard = true }"))
    }
}
