import Foundation
import Testing

@testable import BoarRAG

/// Dec 8, F3 and the desktop runner: "Qual é a capital de Minas Gerais e quando ela foi fundada?" with the 11 Portuguese
/// packs sent ['Minas Gerais' x3, 'Escola de Minas de Ouro Preto'] and LFM3 answered Ouro Preto, 1876. Each pack keeps 2
/// passages per article, but the V24 rerank took the best 4 of the 24 from every pack together: the same article from
/// several packs filled the sources and Belo Horizonte, found by the search, never reached the prompt
/// (android RerankArticleCapTest).
@Suite struct RerankArticleCapTests {
    private func c(_ id: String, _ title: String) -> Chunk { Chunk(chunkId: id, docId: id, title: title, body: "\(title) \(id)") }

    private func sourceText(_ name: String) throws -> String {
        try Fixtures.text(Fixtures.root.appendingPathComponent("Sources/BoarRAG/\(name)"))
    }

    @Test func oneArticleTakesAtMost2OfTheSourcesAcrossPacks() {
        let ordered = [
            c("pack:core:1", "Minas Gerais"), c("pack:geo:2", "Minas Gerais"), c("pack:hist:3", "minas gerais "),
            c("pack:core:4", "Belo Horizonte"), c("pack:school:5", "Escola de Minas de Ouro Preto"),
        ]
        #expect(PassageRerank.capPerArticle(ordered, 4).map(\.chunkId) == ["pack:core:1", "pack:geo:2", "pack:core:4", "pack:school:5"])
    }

    @Test func passagesOverTheCapStillFillPlacesNothingElseTakes() {
        let ordered = [c("a:1", "Minas Gerais"), c("b:2", "Minas Gerais"), c("c:3", "Minas Gerais"), c("d:4", "Belo Horizonte")]
        #expect(PassageRerank.capPerArticle(ordered, 4).map(\.chunkId) == ["a:1", "b:2", "d:4", "c:3"])
    }

    @Test func theQuestionsLanguageFillsFirstItsPassagesOverTheCapIncluded() {
        // CodeRabbit, PR 167: another language's passages only fill places the question's language leaves (PackLanguageOrder).
        let ordered = [
            c("pack:pt-a:1", "Minas Gerais"), c("pack:pt-b:2", "Minas Gerais"), c("pack:pt-c:3", "Minas Gerais"),
            c("pack:en:4", "Belo Horizonte"),
        ]
        let later: (Chunk) -> Bool = { $0.chunkId.hasPrefix("pack:en:") }
        #expect(PassageRerank.capPerArticle(ordered, 4, later: later).map(\.chunkId) == ["pack:pt-a:1", "pack:pt-b:2", "pack:pt-c:3", "pack:en:4"])
        #expect(PassageRerank.capPerArticle(ordered, 3, later: later).map(\.chunkId) == ["pack:pt-a:1", "pack:pt-b:2", "pack:pt-c:3"])
    }

    @Test func theSearchsPoolCapsWithinTheLanguageOrder() throws {
        let src = try sourceText("Retriever.swift")
        #expect(src.contains("private func retrieveAll("))
        let body = try #require(src.components(separatedBy: "private func retrieveAll(").last?.components(separatedBy: "\n    private func ").first)
        #expect(body.contains("topK) { order?.otherLanguage($0) == true }"))
    }

    @Test func theRerankAppliesTheCap() throws {
        let src = try sourceText("PassageRerank.swift")
        #expect(src.contains("func rerank("))
        let body = try #require(src.components(separatedBy: "func rerank(").last?.components(separatedBy: "\n    }\n").first)
        #expect(body.contains("capPerArticle("))
    }

    @Test func theSearchsPoolAppliesTheCapSoTheRerankSeesOtherArticles() throws {
        // With 11 packs the English name "Minas Gerais" brought its article from every pack: Belo Horizonte never got in.
        let src = try sourceText("Retriever.swift")
        #expect(src.contains("private func retrieveAll("))
        let body = try #require(src.components(separatedBy: "private func retrieveAll(").last?.components(separatedBy: "\n    private func ").first)
        #expect(body.contains("PassageRerank.capPerArticle("))
    }
}
