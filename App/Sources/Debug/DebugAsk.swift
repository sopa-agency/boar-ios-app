#if DEBUG
import Foundation
import os

/// `-uiAsk "first question|second question"` (DEBUG): once BOAR is ready, asks each question in a new chat, one after
/// the other, and logs each answer's sources (`debug-ask` lines), for smoke tests without taps. With `-uiAskSourcesOnly`
/// it logs the retrieved sources and stops each answer there (a slow model on the Simulator).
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
            let sourcesOnly = UserDefaults.standard.bool(forKey: "uiAskSourcesOnly")
            while chat.isAnswering {
                if sourcesOnly, chat.messages.last(where: { !$0.isUser })?.sources.isEmpty == false { break }
                try? await Task.sleep(for: .milliseconds(500))
            }
            let answer = chat.messages.last { !$0.isUser }
            if sourcesOnly && chat.isAnswering {
                let sources = answer?.sources.map { "[\($0.number)] \($0.title) | \($0.source)" } ?? []
                chat.stop()
                while chat.isAnswering { try? await Task.sleep(for: .milliseconds(200)) }
                log.info("Q: \(q, privacy: .public)")
                for s in sources { log.info("  \(s, privacy: .public)") }
                continue
            }
            let sources = answer?.sources.map { "[\($0.number)] \($0.title) | \($0.source)" } ?? []
            log.info("Q: \(q, privacy: .public)")
            for s in sources { log.info("  \(s, privacy: .public)") }
            log.info("  A: \(String((answer?.text ?? "").prefix(240)), privacy: .public)")
        }
        log.info("done")
    }
}
#endif
