#if DEBUG
import Foundation
import os

/// `-uiAsk "first question|second question"` (DEBUG): once BOAR is ready, asks each question in a new chat, one after
/// the other, and logs each answer's sources (`debug-ask` lines), for smoke tests without taps.
@MainActor
enum DebugAsk {
    private static let log = Logger(subsystem: "team.sopa.boar", category: "debug-ask")

    static func runIfRequested(_ model: AppModel) async {
        guard let raw = UserDefaults.standard.string(forKey: "uiAsk"), !raw.isEmpty else { return }
        let questions = raw.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for q in questions {
            guard let chat = model.chat else { return }
            model.newChat()
            try? await Task.sleep(for: .milliseconds(500))
            _ = chat.send(q)
            try? await Task.sleep(for: .seconds(1))
            while chat.isAnswering { try? await Task.sleep(for: .milliseconds(500)) }
            let answer = chat.messages.last { !$0.isUser }
            let sources = answer?.sources.map { "[\($0.number)] \($0.title) | \($0.source)" } ?? []
            log.info("Q: \(q, privacy: .public)")
            for s in sources { log.info("  \(s, privacy: .public)") }
            log.info("  A: \(String((answer?.text ?? "").prefix(240)), privacy: .public)")
        }
        log.info("done")
    }
}
#endif
