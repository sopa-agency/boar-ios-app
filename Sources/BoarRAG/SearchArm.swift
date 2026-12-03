import BoarModels
import Foundation

/// Which sources an answer reads (android `SearchArm.kt`, adam 1 Dec): "D", today's compressed sources
/// (`Compress.forAnswer`, or Deep Research's own per sub-question), or "S1-1000", those and then more of the top 3 articles
/// up to about 1,000 source tokens (`MoreOfArticle`). S1 only on a phone that qualifies (12 GB, `qualifies`): in the chat
/// when Settings › Read more sources is on, and always in Deep Research. Everywhere else D, byte for byte as before. The
/// receipt and the bench's rows say which ran ("searchArm"). Lives in BoarRAG because `MoreOfArticle` reads its budget.
public enum SearchArm {
    public static let d = "D"
    public static let s1_1000 = "S1-1000"
    public static let all = [d, s1_1000]

    /// A 12 GB phone: the same rule as Ling's "fine from" RAM (`SetupModel.twelveGbPhone`).
    public static func qualifies(totalRamBytes: Int64) -> Bool { SetupModel.twelveGbPhone(totalRamBytes) }

    /// About 1,300 prompt tokens with S1 plus a 1,024-token answer need the 4,096-token context a 12 GB phone opens by
    /// default; a smaller custom context stays D (CodeRabbit on android #146).
    public static let s1MinContext = 4096
    private static func fits(_ contextTokens: Int?) -> Bool { contextTokens.map { $0 >= s1MinContext } ?? true }

    /// The chat's answer (Staged, or the plain pipeline): S1 when the switch is on and the phone qualifies, and the model's
    /// context (`contextTokens`, the opened one; nil: unknown) has room for it.
    public static func forChat(readMoreSources: Bool, totalRamBytes: Int64, contextTokens: Int? = nil) -> String {
        readMoreSources && qualifies(totalRamBytes: totalRamBytes) && fits(contextTokens) ? s1_1000 : d
    }

    /// Deep Research: S1 on a phone that qualifies, whatever the switch.
    public static func forDeepResearch(totalRamBytes: Int64, contextTokens: Int? = nil) -> String {
        qualifies(totalRamBytes: totalRamBytes) && fits(contextTokens) ? s1_1000 : d
    }

    /// The sources' token budget of an arm that reads more; nil for D.
    public static func budget(_ arm: String?) -> Int? { arm == s1_1000 ? s1Budget : nil }

    /// S1-1000's sources budget, in tokens (4 characters a token, as Compress counts them).
    public static let s1Budget = 1000
}
