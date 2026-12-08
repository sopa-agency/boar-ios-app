import Foundation

/// Settings › Chats › Creativity (adam, Dec 8): how freely the model writes its answers. Low by default, so a small model
/// invents less; the user can turn it up for more varied, creative answers. Port of AnswerTemperature.kt (the Kotlin object is
/// in `engine.answer`; here it sits in BoarCore beside `Sampling` and `AppSettings`, which both name it).
///
/// Balanced 0.3 is the default: measured on the desktop (Dec 2, Qwen3 1.7B and Ling, 0.7 vs 0.3) it had no looping answers
/// (3 at 0.7 on the 20 hardest questions) and fewer unsupported numbers, with no loss on anything measured. Temperature
/// doesn't stop invention when the search finds nothing: that is the search's job. Below 0.2 a small model tends to repeat
/// itself, so Precise stops there. Creative is 0.7, BOAR's answers before 2.2.
///
/// Read by the answer paths (AnswerPipeline, StagedAnswer, PlanExecutor); Deep Research keeps its own stage temperatures and
/// the plugins theirs.
public enum AnswerTemperature {
    public enum Level: String, CaseIterable, Sendable {
        case precise, balanced, creative

        public var id: String { rawValue }
        public var temperature: Float {
            switch self {
            case .precise: 0.2
            case .balanced: 0.3
            case .creative: 0.7
            }
        }

        /// The level stored as `id`; the default when unset or unknown.
        public static func of(_ id: String?) -> Level { allCases.first { $0.id == id } ?? AnswerTemperature.default }
    }

    public static let `default` = Level.balanced

    /// The level in use. One shared instance serves the app; tests make their own so none changes what another reads.
    final class Store: @unchecked Sendable {
        private let lock = NSLock()
        private var level = AnswerTemperature.default
        init() {}
        var current: Float { lock.withLock { level.temperature } }
        var inUse: Level { lock.withLock { level } }
        func use(_ id: String?) { lock.withLock { level = Level.of(id) } }
    }
    static let shared = Store()

    /// The level in use (an evaluation's manifest names it).
    public static var levelInUse: Level { shared.inUse }

    /// The temperature the next answer samples at.
    public static var current: Float { shared.current }

    /// Sets the level for the answers that follow: the chat's setting before each answer, the default for an evaluation.
    public static func use(_ id: String?) { shared.use(id) }
}
