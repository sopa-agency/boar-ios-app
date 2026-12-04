import Testing

@testable import BoarCore

/// android VoiceStopTest: why dictation stopped, the language it listens in, and the fallback that waits and never listens over a stop.
struct VoiceStopTests {
    @Test func aMissingLanguagePackRetriesOnceInThePhonesLanguage() {
        #expect(VoiceStop.retryInPhoneLanguage(VoiceStop.languageNotSupported, askedLanguage: true))
        #expect(VoiceStop.retryInPhoneLanguage(VoiceStop.languageUnavailable, askedLanguage: true))
        #expect(!VoiceStop.retryInPhoneLanguage(VoiceStop.languageUnavailable, askedLanguage: false))
        #expect(!VoiceStop.retryInPhoneLanguage(VoiceStop.speechTimeout, askedLanguage: true))
    }

    @Test func englishOnAnEnglishPhoneListensInThePhonesEnglish() {
        #expect(VoiceStop.recognizerLanguage("en", phoneTag: "en-GB") == "en-GB")
        #expect(VoiceStop.recognizerLanguage("pt", phoneTag: "pt-PT") == "pt-PT")
        #expect(VoiceStop.recognizerLanguage("en", phoneTag: "pt-BR") == "en-US")
        #expect(VoiceStop.recognizerLanguage("pt", phoneTag: "en-GB") == "pt-BR")
        #expect(VoiceStop.recognizerLanguage(nil, phoneTag: "en-GB") == nil)
    }

    /// iOS only (review of #81): an English iPhone set to Brazil asks for en-BR; with no pack for it, en-US.
    @Test func aRegionWithoutASpeechPackFallsBackToTheLanguagesCommonVariant() {
        #expect(VoiceStop.commonVariant(of: "en-BR") == "en-US")
        #expect(VoiceStop.commonVariant(of: "pt-PT") == "pt-BR")
        #expect(VoiceStop.commonVariant(of: "en-US") == nil)
        #expect(VoiceStop.commonVariant(of: "pt-BR") == nil)
        #expect(VoiceStop.commonVariant(of: "fr-FR") == nil)
    }

    @Test func eachStopSaysWhyANormalEndOrATapOnStopSaysNothing() {
        #expect(VoiceStop.note(nil) == nil)
        #expect(VoiceStop.note(VoiceStop.client) == nil)
        #expect(VoiceStop.note(VoiceStop.speechTimeout) == .heardNothing)
        #expect(VoiceStop.note(VoiceStop.noMatch) == .heardNothing)
        #expect(VoiceStop.note(VoiceStop.insufficientPermissions) == .permission)
        #expect(VoiceStop.note(VoiceStop.languageUnavailable) == .language)
        #expect(VoiceStop.note(VoiceStop.audio) == .audio)
        #expect(VoiceStop.note(VoiceStop.recognizerBusy) == .busy)
        #expect(VoiceStop.note(4) == .other(code: 4))
    }

    // The X6 log: the retry 4 ms later got error 11.
    @Test func aRetryQueuedBeforeAStopOrANewStartDoesntListen() {
        #expect(VoiceStop.retryDelayMs >= 300)
        var sessions = VoiceStop.Sessions()
        sessions.next() // start
        let queued = sessions.current
        #expect(sessions.isCurrent(queued))
        sessions.next() // stop, or a new start (which stops first)
        #expect(!sessions.isCurrent(queued))
    }

    // android VoiceOpenMicTest (the engine's part): the chat's open mic.
    @Test func threeWordsOrMoreGoAtAPauseFewerWait() {
        #expect(VoiceStop.readyToSend("what is photosynthesis"))
        #expect(VoiceStop.readyToSend("  qual a capital do Brasil  "))
        #expect(!VoiceStop.readyToSend("ok"))
        #expect(!VoiceStop.readyToSend("hum, so"))
        #expect(!VoiceStop.readyToSend(""))
        // A word has a letter or a digit (Kotlin isLetterOrDigit): "1 2 3" counts, fractions like ½ don't.
        #expect(VoiceStop.readyToSend("1 2 3"))
        #expect(!VoiceStop.readyToSend("½ ½ ½"))
        // Punctuation alone isn't a word.
        #expect(!VoiceStop.readyToSend("so - ok ..."))
    }

    @Test func eraseAndStopSaidAloneAreCommandsInEnglishAndPortuguese() {
        #expect(VoiceStop.command("erase") == .erase)
        #expect(VoiceStop.command(" Erase. ") == .erase)
        #expect(VoiceStop.command("apagar") == .erase)
        #expect(VoiceStop.command("Stop") == .stop)
        #expect(VoiceStop.command("parar!") == .stop)
        // Inside a question they're words.
        #expect(VoiceStop.command("stop the war") == nil)
        #expect(VoiceStop.command("how to erase a disk") == nil)
        #expect(VoiceStop.command("") == nil)
        // A number after it makes it text (CodeRabbit).
        #expect(VoiceStop.command("erase 123") == nil)
    }

    @Test func aMinuteWithoutAWordClosesTheOpenMic() {
        #expect(!VoiceStop.idleOff(lastHeardMs: 0, nowMs: 59_999))
        #expect(VoiceStop.idleOff(lastHeardMs: 0, nowMs: 60_000))
    }

    @Test func theSendWaitsAWhileAfterAPause() {
        #expect(VoiceStop.sendHoldMs >= 2000)
    }

    @Test func silenceKeepsTheMicOnRealErrorsCloseIt() {
        #expect(VoiceStop.keepListening(nil))
        #expect(VoiceStop.keepListening(VoiceStop.speechTimeout))
        #expect(VoiceStop.keepListening(VoiceStop.noMatch))
        #expect(!VoiceStop.keepListening(VoiceStop.client))
        #expect(!VoiceStop.keepListening(VoiceStop.insufficientPermissions))
        #expect(!VoiceStop.keepListening(VoiceStop.audio))
    }
}
