import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// The "Licence and sources" view's data and the attribution on source lines (PackLicencesTest.kt; licence audit, Dec 5).
@Suite struct PackLicencesTests {
    private let lawSources = #"{"lawtext":{"documents":877,"licenses":{"Texto oficial: excluído da proteção":555}}}"#
    private let topicMeta: [String: String] = [
        "format": "boar-knowledge-pack", "formatVersion": "2", "language": "pt", "name": "Artes, literatura e música (português)",
        "license": "CC BY-SA 4.0 (Wikipedia); Domínio público (Wikisource)",
        "notice": "Artes. A BOAR topic pack, built 2026-12-02.\n\nWikipédia: texto de artigos. Changes: converted to plain text, cut by length.",
        "sources": #"{"wikisource":{"documents":564,"licenses":{"Domínio público (Wikisource)":564}},"ptwiki":{"dataset":"HuggingFaceFW/finewiki (ptwiki)","shards":["a.parquet"],"articles":6407},"selection":{"file":"arts-pt.tsv","sha256":"x"},"redirects":"r.sql.gz","pageviews":"p.tsv","days":2}"#,
        "builtAt": "2026-12-02T09:45:18.745Z",
    ]

    @Test func aTopicPacksNameLicenceNoticeSourcesAndBuiltDayComeFromItsMeta() {
        let l = PackLicences.of("topic-arts-pt", meta: topicMeta)
        #expect(l.name == "Artes, literatura e música (português)")
        #expect(l.license == "CC BY-SA 4.0 (Wikipedia); Domínio público (Wikisource)")
        #expect(l.notice?.hasPrefix("Artes. A BOAR topic pack") == true)
        #expect(l.builtAt == "2026-12-02")
        // Build inputs (selection, redirects, pageviews, days) are not sources.
        #expect(l.sources.map(\.key) == ["wikisource", "ptwiki"])
        #expect(l.sources.map(\.name) == ["Wikisource", "Portuguese Wikipedia"])
        #expect(PackLicences.of("x", meta: topicMeta, pt: true).sources[1].name == "Wikipédia em português")
        #expect(l.sources[0].documents == 564)
        #expect(l.sources[0].licenses == ["Domínio público (Wikisource)"])
        #expect(l.sources[1].documents == 6407)
        #expect(l.credits == [.wikipediaPt])
        #expect(!l.legal)
    }

    @Test func aCorePackWithoutANoticeStillShowsItsLicenceAndNoNotice() {
        let l = PackLicences.of("wiki-core-en.v2", meta: [
            "name": "Encyclopedia core (English)", "license": "CC BY-SA 4.0 (Wikipedia)",
            "sources": #"{"enwiki":{"dataset":"HuggingFaceFW/finewiki (enwiki)","articles":49156}}"#,
        ])
        #expect(l.notice == nil)
        #expect(l.credits == [.wikipediaEn])
        #expect(l.builtAt == nil)
        // No name: the pack's id.
        #expect(PackLicences.of("local-x", meta: [:]).name == "local-x")
    }

    @Test func theLawPackIsLegalByItsLawTextSourceOrByADisclaimerKey() {
        #expect(PackLicences.of("topic-law-pt", meta: ["sources": lawSources]).legal)
        let future = PackLicences.of("p", meta: ["disclaimer": "Not legal advice."])
        #expect(future.legal)
        #expect(future.disclaimer == "Not legal advice.")
        #expect(!PackLicences.of("p", meta: topicMeta).legal)
    }

    @Test func cdcAndNlmCreditsOnlyForPacksThatHoldTheirTextReadFromTheMeta() {
        let cdc = PackLicences.of("cp-cdc-travel", meta: [
            "name": "CDC travel health by destination (Commonplace)", "source": "CDC travel health", "license": "Public domain (U.S. government work)",
        ])
        #expect(cdc.credits == [.cdc])
        // A format-1 pack's plain-text source is its one source.
        #expect(cdc.sources.map(\.name) == ["CDC travel health"])
        let nlm = PackLicences.of("cp-medlineplus", meta: ["name": "MedlinePlus health topics (Commonplace)", "license": "Public domain (U.S. NLM)"])
        #expect(nlm.credits == [.nlm])
        #expect(PackLicences.credits([PackLicences.of("a", meta: topicMeta), cdc]) == [.wikipediaPt, .cdc])
        // "cdc" inside a word is not the CDC.
        #expect(PackLicences.of("p", meta: ["name": "abcdcde"]).credits.isEmpty)
        #expect(PackLicences.credits([]).isEmpty)
    }

    @Test func creditLinesAPackAsksForAreKeptAsWritten() {
        let l = PackLicences.of("p", meta: ["credits": "Courtesy of MedlinePlus from the National Library of Medicine\n\n Source: CDC \n"])
        #expect(l.creditLines == ["Courtesy of MedlinePlus from the National Library of Medicine", "Source: CDC"])
        #expect(l.credits == [.cdc, .nlm])
    }

    @Test func licenceLinksInTheOrderTheLicenceStringNamesThem() {
        let links = PackLicences.licenceLinks("CC BY-SA 4.0 (Wikipedia); CC BY 4.0 (OpenStax)")
        #expect(links.map(\.name) == ["CC BY-SA 4.0", "CC BY 4.0"])
        #expect(links.map(\.url) == [PackLicences.ccBySa4, "https://creativecommons.org/licenses/by/4.0/"])
        #expect(PackLicences.licenceLinks("CC BY-SA 3.0").map(\.url) == ["https://creativecommons.org/licenses/by-sa/3.0/"])
        #expect(PackLicences.licenceLinks("Official texts").isEmpty)
        #expect(PackLicences.licenceLinks(nil).isEmpty)
    }

    @Test func badSourcesJsonReadsAsNoSources() {
        #expect(PackLicences.sources("not json").isEmpty)
        #expect(PackLicences.sources(nil).isEmpty)
        #expect(PackLicences.sources("[1,2]").isEmpty)
    }

    @Test func anAnswerCitingALawTextIsToldApartFromOneThatDoesnt() {
        #expect(PackLicences.citesLawText(["Wikipedia — https://pt.wikipedia.org/wiki/X", "Official text — https://www.planalto.gov.br/ccivil_03/leis/l8078.htm (Texto oficial)"]))
        #expect(!PackLicences.citesLawText(["Wikipedia — https://pt.wikipedia.org/wiki/Official_text", nil, "notes.txt"]))
        #expect(!PackLicences.citesLawText([]))
    }

    // Attribution (article_meta.attribution): Stack Exchange-style author credit, read when the column exists.

    @Test func theSourceLineKeepsLabelUrlAndLicenceAndAddsTheAttributionWhenThereIsOne() {
        #expect(Packs.sourceLine("Nosebleed", .enwiki, url: nil, license: nil, attribution: nil) == "Wikipedia — https://en.wikipedia.org/wiki/Nosebleed")
        #expect(Packs.sourceLine("Q", .reference, url: "https://a.example/q/1", license: "CC BY-SA 4.0", attribution: "") == "Reference — https://a.example/q/1 (CC BY-SA 4.0)")
        #expect(Packs.sourceLine("Q", .reference, url: "https://a.example/q/1", license: "CC BY-SA 4.0", attribution: "asked by Ana, answered by Bo")
            == "Reference — https://a.example/q/1 (CC BY-SA 4.0) · asked by Ana, answered by Bo")
        // Still shareable by Press: PressReceiptTests.
    }

    private func packWithMeta(attribution: Bool) throws -> (WikiPack, Int64) {
        let dir = try Fixtures.tempDir("boar-licence")
        let db = try SqliteDatabase(path: Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("mini.sqlite"), in: dir))
        let id = try #require(try db.query("SELECT id FROM articles ORDER BY id LIMIT 1", args: []) { $0.long(0) }.first)
        if attribution {
            try db.exec("CREATE TABLE article_meta (article_id INTEGER PRIMARY KEY, url TEXT, license TEXT, attribution TEXT)")
            try db.execute("INSERT INTO article_meta VALUES (?, ?, ?, ?)", args: [.integer(id), .text("https://a.example/q/1"), .text("CC BY-SA 4.0"), .text("asked by Ana (https://a.example/u/1)")])
        } else {
            try db.exec("CREATE TABLE article_meta (article_id INTEGER PRIMARY KEY, url TEXT, license TEXT)")
            try db.execute("INSERT INTO article_meta VALUES (?, ?, ?)", args: [.integer(id), .text("https://a.example/q/1"), .text("CC BY-SA 4.0")])
        }
        return (try WikiPack.open(db: db, zstd: ZstdDecoder()), id)
    }

    @Test func aPackWithAnAttributionColumnGivesItToTheArticleAndTheReadersSourceLine() throws {
        let (pack, id) = try packWithMeta(attribution: true)
        #expect(try pack.article(id).attribution == "asked by Ana (https://a.example/u/1)")
        let a = try #require(SourceArticle.read(docId: "pack:p:a\(id)", title: "x", kb: KnowledgeBase(db: SqliteDatabase.inMemory()), packs: [.format2("p", pack)]))
        #expect(a.source?.hasSuffix("(CC BY-SA 4.0) · asked by Ana (https://a.example/u/1)") == true, "\(a.source ?? "nil")")
    }

    @Test func aPackWhoseArticleMetaHasOnlyUrlAndLicenceReadsAsBefore() throws {
        let (pack, id) = try packWithMeta(attribution: false)
        #expect(try pack.article(id).attribution == nil)
        #expect(try pack.article(id).license == "CC BY-SA 4.0")
    }

    @Test func aChatSourceFromAHitCarriesTheAttribution() {
        let hit = PackHit(articleId: 1, chunkId: 2, title: "Q", section: "", text: "text", start: 0, end: 4, score: 1.0, via: "bm25", source: .reference, views: 0,
                          lead: true, action: false, url: "https://a.example/q/1", license: "CC BY-SA 4.0", attribution: "asked by Ana")
        #expect(Packs.packHitToChunk("p", hit).source == "Reference — https://a.example/q/1 (CC BY-SA 4.0) · asked by Ana")
    }
}
