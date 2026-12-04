import BoarCore
import Foundation
import Synchronization

/// "Use this setup in chat" (wizard step 5, BOAR-82): a run made with a Custom engine setup offers it to the chat. Auto
/// runs (`run` nil) and runs whose setup the chat already has offer nothing (android engine/eval `SetupForChat.kt`).
public enum SetupForChat {
    public static func offer(run: EngineTweaks?, chat: EngineTweaks) -> EngineTweaks? {
        guard let run, run != chat else { return nil }
        return run
    }
}

/// Back on the evaluation run screen (adam, 30 Nov: "the back button doesn't work while running. It should be disabled
/// or a toast about stopping first"): while a run goes, Back stays and says to stop first; after Stop or the end, it
/// leaves (android engine/eval `RunBack.kt`).
public enum RunBack {
    public enum Action: Sendable, Equatable { case stopFirst, leave }

    public static func onBack(running: Bool) -> Action { running ? .stopFirst : .leave }
}

/// A saved run's file name (adam, 30 Nov): "boar-eval-2026-11-30-1939.jsonl", the run's start in the phone's own time,
/// instead of the run id ("eval-2026-11-30T22-39-50-280Z", UTC) (android engine/eval `ExportName.kt`).
public enum ExportName {
    public static func of(_ runId: String?, _ ext: String, zone: TimeZone = .current) -> String {
        guard let runId, let utc = date(runId) else { return "boar-eval" + (runId.map { "-\($0)" } ?? "") + ".\(ext)" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return "boar-eval-\(f.string(from: utc)).\(ext)"
    }

    /// The start an id like "eval-2026-11-30T22-39-50-280Z" names; nil for any other id.
    private static func date(_ runId: String) -> Date? {
        guard let m = runId.wholeMatch(of: /eval-(\d{4}-\d{2}-\d{2})T(\d{2})-(\d{2})-(\d{2})-(\d{3})Z/) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f.date(from: "\(m.1) \(m.2):\(m.3):\(m.4).\(m.5)")
    }
}

/// The run page's answer cards (adam's approved mock-up, 30 Nov): the model and style once, as a header over its answers,
/// and each answer's sources as chips, each once. Pure (android engine/eval `AnswerCards.kt`).
public enum AnswerCards {
    /// Sources as chips: each title once (case and spaces aside), in the order retrieved.
    public static func chips(_ titles: [String]) -> [String] {
        var seen = Set<String>()
        return titles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// One model and style (its pass: succinct, detailed, deep) with its counts and its rows' places in the run.
    public struct Group: Sendable, Equatable {
        public var modelId: String?
        public var pass: String
        public var passed: Int
        public var failed: Int
        public var known: Int
        public var places: [Int]
    }

    /// The answers by model and style, in the order the run reached them; inside, by topic in the scorecard's order.
    public static func groups(_ card: Scorecard.Card) -> [Group] {
        var topicOrder: [String: Int] = [:]
        for (i, t) in card.topics.enumerated() where topicOrder[t.topic] == nil { topicOrder[t.topic] = i }
        struct Key: Hashable { let model: String?; let pass: String }
        var keys: [Key] = []
        var places: [Key: [Int]] = [:]
        for (i, r) in card.rows.enumerated() {
            let k = Key(model: r.modelId, pass: r.pass)
            if places[k] == nil { keys.append(k) }
            places[k, default: []].append(i)
        }
        return keys.map { k in
            let ps = places[k] ?? []
            let rs = ps.map { card.rows[$0] }
            // A stable sort, as Kotlin's sortedBy: same topic keeps the run's order.
            let sorted = ps.enumerated().sorted {
                let a = topicOrder[card.rows[$0.element].topic] ?? Int.max, b = topicOrder[card.rows[$1.element].topic] ?? Int.max
                return a != b ? a < b : $0.offset < $1.offset
            }.map(\.element)
            return Group(modelId: k.model, pass: k.pass, passed: rs.filter { $0.verdict == .pass }.count,
                         failed: rs.filter { $0.verdict == .fail }.count, known: rs.filter { $0.verdict == .known }.count, places: sorted)
        }
    }
}

/// Each saved run's score for the Evaluations list, read once: a finished run doesn't change, but its trend is against the
/// run before it, so the key is the run's row count and that run's id and row count. Deleting (or adding) the run it
/// compares with computes it again instead of keeping a stale trend (CodeRabbit). Thread-safe (android engine/eval
/// `RunScoreCache.kt`).
public final class RunScoreCache<T: Sendable>: Sendable {
    private struct Key: Equatable, Sendable { let rows: Int; let previous: String?; let previousRows: Int? }
    private let cache = Mutex<[String: (Key, T)]>([:])

    public init() {}

    public func get(_ run: RunMeta, previous: RunMeta?, compute: () -> T) -> T {
        let key = Key(rows: run.rows, previous: previous?.runId, previousRows: previous?.rows)
        if let hit = cache.withLock({ $0[run.runId] }), hit.0 == key { return hit.1 }
        let value = compute()
        cache.withLock { $0[run.runId] = (key, value) }
        return value
    }
}
