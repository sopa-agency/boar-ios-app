import BoarCore
import BoarRAG
import Foundation
import Testing

/// A Portuguese format-2 pack (topic packs): built by scripts/build-wiki-pack.mjs --lang pt from pt-mini.jsonl, its keyword
/// index has no English stemmer (meta.tokenizer) and its articles are pt.wikipedia's (source ptwiki). The app must stem the
/// question the same way and resolve titles and redirects among ptwiki articles (WikiPackLanguageTest.kt).
@Suite(.serialized) struct WikiPackLanguageTests {
    static let opened = OpenedPacks()
    static func pack() throws -> WikiPack { try opened.pack("pt-mini") }

    @Test func theFixtureIsAPortuguesePackWithoutTheEnglishStemmer() throws {
        let p = try Self.pack()
        #expect(p.meta["language"] == "pt")
        #expect(p.meta["tokenizer"] == "unicode61 remove_diacritics 2")
    }

    @Test func aQuestionIsStemmedWithThePacksOwnTokenizerNotPorter() throws {
        // Porter would cut "corações" to "coracoe"; the index holds whole words.
        let stems = try Self.pack().stems("corações devastação").map(\.stem)
        #expect(stems == ["coracoes", "devastacao"])
    }

    @Test func titlesAndRedirectsResolveAmongPtWikipediaArticles() throws {
        let p = try Self.pack()
        let mata = try p.resolveTitle("Mata Atlântica", fuzzy: false)
        #expect(mata == 1)
        #expect(try p.resolveTitle("Floresta Atlântica", fuzzy: false) == mata)
        #expect(try p.article(#require(mata)).source == .ptwiki)
    }

    @Test func aQuestionNamingAnArticleGetsThatArticleFirst() throws {
        let hits = try Self.pack().search("O que causou a devastação da Mata Atlântica?")
        #expect(!hits.isEmpty, "hits: \(hits.map(\.title))")
        #expect(hits.first?.title == "Mata Atlântica")
    }

    @Test func portugueseKeywordsFindThePassageThatHoldsThem() throws {
        let hits = try Self.pack().search("ciclos do café e da cana-de-açúcar")
        #expect(hits.contains { $0.title == "Mata Atlântica" && $0.section == "Devastação" }, "hits: \(hits.map { $0.title + " / " + $0.section })")
    }

    @Test func aPtWikipediaHitLinksToPtWikipediaAndKeepsItsPlainTitle() throws {
        #expect(Packs.articleUrl("Mata Atlântica", .ptwiki) == "https://pt.wikipedia.org/wiki/Mata_Atl%C3%A2ntica")
        let hit = try #require(try Self.pack().search("Fado Lisboa").first { $0.title == "Fado" })
        let chunk = Packs.packHitToChunk("pt-mini", hit)
        #expect(chunk.title == "Fado")
        #expect((chunk.source ?? "").hasPrefix("Wikipedia \u{2014} https://pt.wikipedia.org/wiki/Fado"), "\(chunk.source ?? "")")
    }
}
