import BoarCore
import BoarRAG
import Foundation
import Testing

/// Both language cores installed (t9 0610, "find the gap"): a Portuguese question got English articles above the
/// Portuguese ones, since the PT-to-EN lexicon names English articles and the merge weighed every pack the same. A
/// question's own language's packs (meta.language) now rank first; another language's packs fill the places left
/// (PackLanguageOrderTest.kt).
@Suite struct PackLanguageOrderTests {
    struct Fixture {
        let kb: KnowledgeBase
        let pt: OpenPack
        /// The English fixture pack labelled English, as the English core is.
        let en: OpenPack
        /// The same pack without meta.language, as older packs are.
        let unlabelled: OpenPack
    }

    static func fixture() throws -> Fixture {
        let tmp = try Fixtures.tempDir("pack-lang")
        func copy(_ name: String, as to: String? = nil) throws -> String {
            let path = try Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent(name), in: tmp)
            guard let to else { return path }
            let dest = tmp.appendingPathComponent(to)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(atPath: path, toPath: dest.path)
            return dest.path
        }
        func wiki(_ path: String) throws -> WikiPack { try WikiPack.open(db: SqliteDatabase(path: path), zstd: ZstdDecoder()) }
        let kb = try KnowledgeBase(db: SqliteDatabase(path: copy("kb.sqlite")))
        let pt = OpenPack.format2("local-pt-mini", try wiki(copy("pt-mini.sqlite")))
        let enPath = try copy("mini.sqlite", as: "mini-en.sqlite")
        try SqliteDatabase(path: enPath).execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('language', 'en')")
        let en = OpenPack.format2("local-mini-en", try wiki(enPath))
        let unlabelled = OpenPack.format2("local-mini", try wiki(copy("mini.sqlite")))
        return Fixture(kb: kb, pt: pt, en: en, unlabelled: unlabelled)
    }

    static func search(_ f: Fixture, _ q: String, _ packs: OpenPack..., topK: Int = 6) async throws -> [Chunk] {
        let lexicon = RagTextGoldenTests.lexicon
        return try await Retriever(kb: f.kb, packs: { packs }, embed: { GoldenEmbedding.hashVec($0) }, lexicon: { lexicon }).retrieve(q, topK: topK)
    }

    static func packOf(_ c: Chunk) -> String? {
        guard c.chunkId.hasPrefix("pack:") else { return nil }
        return String(c.chunkId.dropFirst(5).prefix { $0 != ":" })
    }

    static func show(_ r: [Chunk]) -> String { "\(r.map { "\(packOf($0) ?? "null") \($0.title)" })" }

    let ptQuestion = "Fale sobre a Revolução Francesa e o fado em Lisboa"

    @Test func aPortugueseQuestionGetsThePortuguesePacksArticlesBeforeTheEnglishPacks() async throws {
        let f = try Self.fixture()
        let r = try await Self.search(f, ptQuestion, f.en, f.pt)
        // The knowledge base (the built-in corpus) keeps its place; among the packs, the Portuguese one leads.
        #expect(r.first { Self.packOf($0) != nil }?.title == "Fado", "\(Self.show(r))")
        let lastPt = r.lastIndex { Self.packOf($0) == f.pt.id } ?? -1
        let firstEn = r.firstIndex { Self.packOf($0) == f.en.id } ?? -1
        #expect(lastPt >= 0 && (firstEn < 0 || lastPt < firstEn), "\(Self.show(r))")
    }

    @Test func theEnglishPackStillFillsThePlacesThePortugueseOneLeaves() async throws {
        let f = try Self.fixture()
        let r = try await Self.search(f, ptQuestion, f.en, f.pt)
        #expect(r.contains { Self.packOf($0) == f.en.id && $0.title == "French Revolution" }, "\(Self.show(r))")
    }

    @Test func anEnglishQuestionGetsTheEnglishPacksArticlesBeforeThePortuguesePacks() async throws {
        let f = try Self.fixture()
        for q in ["Tell me about the French Revolution and fado in Lisbon", "What is the Pantanal, and what was the French Revolution?"] {
            let r = try await Self.search(f, q, f.en, f.pt)
            let lastEn = r.lastIndex { Self.packOf($0) == f.en.id } ?? -1
            let firstPt = r.firstIndex { Self.packOf($0) == f.pt.id } ?? -1
            #expect(lastEn >= 0 && (firstPt < 0 || lastEn < firstPt), "\(q) \(Self.show(r))")
        }
    }

    @Test func theQuestionsOwnLanguageRanksAsWithItsPackAloneTheOtherLanguageOnlyAddsAfterIt() async throws {
        let f = try Self.fixture()
        func masked(_ c: Chunk) -> String {
            c.chunkId.replacingOccurrences(of: "local-mini-en", with: "x").replacingOccurrences(of: "local-pt-mini", with: "x")
        }
        for q in [
            ptQuestion, "O que é o Pantanal?", "O Pantanal e a Mata Atlântica na Revolução Industrial", "Fado, Lisboa e a Revolução Francesa",
            "Tell me about the French Revolution and fado in Lisbon",
        ] {
            let other = PackLanguageOrder.questionLanguage(q) == "pt" ? f.en.id : f.pt.id
            let alone = try await Self.search(f, q, other == f.en.id ? f.pt : f.en).map(masked)
            let both = try await Self.search(f, q, f.en, f.pt).filter { Self.packOf($0) != other }.map(masked)
            #expect(Array(alone.prefix(both.count)) == both, "\(q)")
        }
    }

    @Test func aPackWithoutALanguageKeepsTodaysOrder() async throws {
        let f = try Self.fixture()
        // The English names the lexicon finds lead, as before (wiki-vital5 and converted packs have no meta.language).
        let r = try await Self.search(f, ptQuestion, f.unlabelled, f.pt)
        let firstPack = try #require(r.first { Self.packOf($0) != nil }, "\(Self.show(r))")
        #expect(firstPack.title == "French Revolution", "\(Self.show(r))")
        #expect(Self.packOf(firstPack) == f.unlabelled.id)
    }

    @Test func aPortugueseQuestionWithOnlyTheEnglishPackKeepsTodaysOrder() async throws {
        let f = try Self.fixture()
        #expect(try await Self.search(f, ptQuestion, f.unlabelled).map(\.title) == (try await Self.search(f, ptQuestion, f.en).map(\.title)))
    }
}
