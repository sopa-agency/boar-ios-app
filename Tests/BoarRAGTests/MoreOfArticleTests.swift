import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// Search arm S1 on the phone (`MoreOfArticle`): after D's compressed sources, whole passages of the top 3 articles until the
/// sources reach the budget, each article's lead first, then its passages closest to the question, article by article in
/// turn (android MoreOfArticleTest, KnowledgeBaseTest).
@Suite struct MoreOfArticleTests {
    /// A passage that costs exactly `tokens` (title "A" plus a newline plus the body, 4 characters a token).
    private func p(_ article: Int, _ order: Int64, _ sim: Double, tokens: Int = 10) -> MoreOfArticle.Passage {
        MoreOfArticle.Passage(chunk: Chunk(chunkId: "c\(article)-\(order)", docId: "d\(article)", title: "A", body: String(repeating: "x", count: tokens * 4 - 2)), order: order, sim: sim)
    }

    /// D's compressed sources: one passage of `tokens`.
    private func base(_ tokens: Int) -> Compress.Result {
        Compress.Result(chunks: [Chunk(chunkId: "d", docId: "dD", title: "D", body: String(repeating: "y", count: tokens * 4 - 2))], keptIndices: [0], tokensBefore: tokens, tokensAfter: tokens)
    }

    private func added(_ f: MoreOfArticle.Filled) -> [String] { f.result.chunks.dropFirst().map(\.chunkId) }

    @Test func eachArticlesLeadFirstThenBySimilarityOneArticleAtATimeInTurn() {
        let a0 = [p(0, 0, 0.1), p(0, 1, 0.9), p(0, 2, 0.5)]
        let a1 = [p(1, 0, 0.2), p(1, 1, 0.3), p(1, 2, 0.8)]
        let a2 = [p(2, 0, 0.0), p(2, 1, 0.7)]
        // 100 used by D's sources; room for 5 passages of 10: round one takes the 3 leads, round two a0's and a1's best.
        let out = MoreOfArticle.fill(base(100), sent: [], whole: [a0, a1, a2], budget: 150)
        #expect(added(out) == ["c0-0", "c0-1", "c1-0", "c1-2", "c2-0"])
        #expect(out.result.tokensAfter == 150)
        #expect(out.addedPerArticle == [2, 2, 1])
        #expect(out.leadsAdded == 3)
    }

    @Test func aPassageThatDoesntFitIsSkippedASmallerOneAfterItStillGoesInNeverOverTheBudget() {
        let a0 = [p(0, 0, 0.1, tokens: 30), p(0, 1, 0.9, tokens: 5)]
        let out = MoreOfArticle.fill(base(80), sent: [], whole: [a0], budget: 100)
        #expect(added(out) == ["c0-1"])
        #expect(out.result.tokensAfter == 85)
        #expect(out.leadsAdded == 0)
    }

    @Test func passagesDAlreadySendsAreNotAddedAgainAndALeadDSentCountsAsAlreadyIn() {
        let a0 = [p(0, 0, 0.1), p(0, 1, 0.9)]
        let out = MoreOfArticle.fill(base(10), sent: ["c0-0"], whole: [a0], budget: 1000)
        #expect(added(out) == ["c0-1"])
        #expect(out.leadsAlreadyInD == 1)
    }

    @Test func sourcesAlreadyOverTheBudgetGetNothingMore() {
        let out = MoreOfArticle.fill(base(1200), sent: [], whole: [[p(0, 0, 0.5)]], budget: 1000)
        #expect(added(out).isEmpty)
        #expect(out.result.tokensAfter == 1200)
        #expect(out.addedPerArticle.reduce(0, +) == 0)
    }

    @Test func theTop3ArticlesAreTheFirst3DifferentDocumentsInTheOrderSearchFoundThem() {
        let found = ["d1", "d1", "d2", "d3", "d2", "d4"].enumerated().map { i, d in Chunk(chunkId: "f\(i)", docId: d, title: d, body: "b") }
        #expect(MoreOfArticle.topArticles(found).map(\.chunkId) == ["f0", "f2", "f3"])
    }

    @Test func aPackPassageIdNamesItsPackAndRow() {
        #expect(MoreOfArticle.packOf(Chunk(chunkId: "pack:et-l4:42", docId: "x", title: "T", body: ""))?.id == "et-l4")
        #expect(MoreOfArticle.packOf(Chunk(chunkId: "pack:et-l4:42", docId: "x", title: "T", body: ""))?.row == 42)
        #expect(MoreOfArticle.packOf(Chunk(chunkId: "v1", docId: "x", title: "T", body: "")) == nil)
    }

    // CodeRabbit on android #146: a file's card shares its docId; Read more sources must not read it as a part of the file.
    @Test func aDocumentsPartsWithEmbeddingsLeaveOutTheFilesCard() throws {
        let kb = try KnowledgeBase(db: SqliteDatabase.inMemory())
        try kb.insertChunk(Chunk(chunkId: "f1-c0", docId: "f1", title: "Report", body: "First part of the report.", collectionId: "col1"), embedding: [1, 0, 0])
        try kb.insertChunk(Chunk(chunkId: "f1\(OwnFiles.cardSuffix)", docId: "f1", title: "Report", body: "BOAR's card for report.pdf: 1 part.", collectionId: "col1"), embedding: [0, 1, 0])
        #expect(try kb.docPartsWithEmbeddings("f1").map(\.chunkId) == ["f1-c0"])
    }
}
