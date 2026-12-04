import Foundation

/// Why dictation stopped (android `VoiceStop`, adam Nov 28 X6: the mic went off without a word). Android's SpeechRecognizer
/// error numbers are kept so the rules and tests match; the iPhone's `Dictation` maps what SpeechAnalyzer throws to them
/// (`VoiceInputController.code`). Pure: no Speech framework here.
public enum VoiceStop {
    public static let audio = 3
    public static let client = 5
    public static let speechTimeout = 6
    public static let noMatch = 7
    public static let recognizerBusy = 8
    public static let insufficientPermissions = 9
    public static let languageNotSupported = 12
    public static let languageUnavailable = 13

    /// How long the fallback waits: retried at once, the speech service was still closing the first session (X6: error 11).
    public static let retryDelayMs = 500

    /// The line to show for a stop.
    public enum Note: Sendable, Equatable {
        case heardNothing, permission, language, audio, busy
        case other(code: Int)
    }

    /// The recognizer's language for the app's ("en", "pt"; nil is System, the device's own). When the device already
    /// speaks that language, its own variant (an en-GB phone has the en-GB pack, not en-US); otherwise en-US or pt-BR.
    public static func recognizerLanguage(_ appLanguage: String?, phoneTag: String) -> String? {
        guard let appLanguage else { return nil }
        if phoneTag.split(separator: "-").first.map(String.init)?.lowercased() == appLanguage.lowercased() { return phoneTag }
        switch appLanguage {
        case "pt": return "pt-BR"
        case "en": return "en-US"
        default: return nil
        }
    }

    /// iOS only: the variant to try when the device's own tag has no speech pack. The language follows the app and the region
    /// the device, so an English iPhone set to Brazil asks for en-BR; English falls back to en-US, Portuguese to pt-BR.
    /// nil when the tag already is that variant or the language has none (the iPhone never stores `languageId`, so the
    /// fallback below never runs here; review of #81).
    public static func commonVariant(of tag: String) -> String? {
        guard let language = tag.split(separator: "-").first.map({ String($0).lowercased() }),
              let variant = recognizerLanguage(language, phoneTag: ""), variant.lowercased() != tag.lowercased() else { return nil }
        return variant
    }

    /// The app's language has no on-device speech pack: listen once more in the device's own language.
    public static func retryInPhoneLanguage(_ error: Int, askedLanguage: Bool) -> Bool {
        askedLanguage && (error == languageNotSupported || error == languageUnavailable)
    }

    /// The chat's open mic (android, adam Dec 3): the mic stays on, and each pause sends what was said, or queues it while BOAR
    /// answers. Fewer than `minWords` words ("ok", "hum, so") don't go: they wait for the next pause and join it.
    public static let minWords = 3

    /// How long the open mic waits after the recognizer's own pause before it sends (adam, Dec 3, F3: "wait more"). Speaking
    /// again within it cancels the send, and the new words join the question.
    public static let sendHoldMs = 2500

    /// Typing while the open mic listens pauses it; it listens again this long after the last key.
    public static let restartAfterTypingMs = 1_000

    /// Gap before listening again after the recognizer closed a session: the speech service is still closing it.
    public static let relistenDelayMs = 300

    /// `said` is long enough to send at a pause: `minWords` words with a letter or a digit (android readyToSend).
    public static func readyToSend(_ said: String) -> Bool {
        said.split(whereSeparator: \.isWhitespace).filter { $0.contains { $0.isLetter || $0.isWholeNumber } }.count >= minWords
    }

    /// A word said alone at a pause in the open mic (adam, Dec 3): not a question.
    public enum Command: Sendable, Equatable { case erase, stop }

    private static let commands: [String: Command] = [
        "erase": .erase, "apagar": .erase, "apaga": .erase, "apague": .erase,
        "stop": .stop, "parar": .stop, "para": .stop, "pare": .stop,
    ]

    /// `said` is only a command word, English or Portuguese ("Erase.", "parar"); nil for anything else.
    public static func command(_ said: String) -> Command? {
        let word = said.trimmingCharacters(in: .whitespacesAndNewlines)
        let core = String(word.drop(while: { !$0.isLetter && !$0.isWholeNumber }).reversed().drop(while: { !$0.isLetter && !$0.isWholeNumber }).reversed())
        return commands[core.lowercased()]
    }

    /// The open mic turns off after this long without a word (adam, Dec 3: "after 1 min no audio, turn off mic").
    public static let idleOffMs = 60_000

    /// Nothing heard since `lastHeardMs`: time to close the open mic.
    public static func idleOff(lastHeardMs: Int, nowMs: Int) -> Bool { nowMs - lastHeardMs >= idleOffMs }

    /// In the open mic, silence isn't an end: the mic listens again instead of closing.
    public static func keepListening(_ error: Int?) -> Bool { error == nil || error == speechTimeout || error == noMatch }

    /// The note to show, or nil: a normal end, or `client` (what a tap on stop gives).
    public static func note(_ error: Int?) -> Note? {
        switch error {
        case nil, client?: nil
        case speechTimeout?, noMatch?: .heardNothing
        case insufficientPermissions?: .permission
        case languageNotSupported?, languageUnavailable?: .language
        case audio?: .audio
        case recognizerBusy?: .busy
        case let code?: .other(code: code)
        }
    }

    /// Which listening session is current: every start and stop moves it on, so a fallback an older session queued (after
    /// `retryDelayMs`) sees it is stale and doesn't listen after a stop or over a newer start. Main actor use.
    public struct Sessions: Sendable {
        public private(set) var current = 0
        public init() {}
        @discardableResult public mutating func next() -> Int { current += 1; return current }
        public func isCurrent(_ id: Int) -> Bool { id == current }
    }
}
