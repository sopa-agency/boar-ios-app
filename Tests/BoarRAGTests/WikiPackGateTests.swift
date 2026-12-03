import BoarCore
import BoarRAG
import Foundation
import Testing

/// The named-article gate of a format-2 pack scales with the pack's size (meta.articles). A 49 K-article pack (the
/// Encyclopedia core) names the article a question asks about even when ordinary words carry most of the question's
/// weight ("Singapore" held 0.22 of a question on the real pack); a full-Wikipedia-size pack keeps the old 0.5 gate
/// (WikiPackGateTest.kt).
@Suite struct WikiPackGateTests {
    /// The mini fixture, saying it has `articles` articles.
    static func packOf(_ articles: Int64, _ name: String) throws -> WikiPack {
        let dir = try Fixtures.tempDir("pack-gate-\(name)")
        let path = try Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("mini.sqlite"), in: dir)
        let db = try SqliteDatabase(path: path)
        try db.execute("UPDATE meta SET value = ? WHERE key = 'articles'", args: [.text(String(articles))])
        return try WikiPack.open(db: db, zstd: ZstdDecoder())
    }

    // "French Revolution" holds about a third of this question's weight in the fixture.
    static let question = "Why did the French Revolution happen and what changed for ordinary people afterwards"

    @Test func aCoreSizePackNamesTheArticleTheQuestionAsksAbout() throws {
        let hits = try Self.packOf(49_156, "core").search(Self.question)
        #expect(!hits.isEmpty, "hits: \(hits.map { $0.title + " " + $0.via })")
        #expect(hits.first?.title == "French Revolution")
        #expect(hits.first?.via == "title")
    }

    @Test func aFullWikipediaSizePackKeepsTheOldGate() throws {
        let hits = try Self.packOf(6_900_000, "full").search(Self.question)
        #expect(!hits.contains { $0.via == "title" }, "hits: \(hits.map { $0.title + " " + $0.via })")
    }
}

/// The named-title gate per pack size: 0.5 from a million articles up (as before), 0.15 at core size and below
/// (NamedGatePolicyTest.kt).
@Suite struct NamedGatePolicyTests {
    @Test func fullWikipediaPacksKeep05() {
        #expect(WikiPackText.namedMinShare(articles: 1_000_000) == WikiPackText.namedMinShareFull)
        #expect(WikiPackText.namedMinShare(articles: 6_900_000) == WikiPackText.namedMinShareFull)
        #expect(WikiPackText.namedMinShareFull == 0.5)
    }

    @Test func coreSizeAndTopicPacksUseTheSmallGate() {
        #expect(WikiPackText.namedMinShare(articles: 49_156) == 0.15)
        #expect(WikiPackText.namedMinShare(articles: 3_000) == 0.15)
    }

    @Test func theGateGrowsWithThePacksSizeInBetween() {
        let gates = [Int64(50_000), 100_000, 200_000, 500_000, 999_999].map { WikiPackText.namedMinShare(articles: $0) }
        #expect(zip(gates, gates.dropFirst()).allSatisfy { $1 > $0 }, "\(gates)")
        #expect(gates.dropFirst().allSatisfy { $0 > 0.15 && $0 < 0.5 }, "\(gates)")
    }

    @Test func aGateSetByHandWinsOverThePacksSize() throws {
        let pack = try WikiPackGateTests.packOf(49_156, "byhand")
        pack.tuning.namedMinShare = 0.5
        #expect(!(try pack.search(WikiPackGateTests.question)).contains { $0.via == "title" })
    }
}
