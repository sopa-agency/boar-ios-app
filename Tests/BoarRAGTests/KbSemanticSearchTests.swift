import BoarCore
import BoarRAG
import Foundation
import Testing

/// The knowledge base's meaning search ranks on ids and embeddings alone and reads only the kept passages whole (F3
/// pack measure: reading every passage's text on each search was a large part of the scan). Its results are the same
/// as ranking the full rows (KbSemanticSearchTest.kt).
@Suite struct KbSemanticSearchTests {
    /// The search as it was: every row read whole, then ranked.
    static func reference(_ path: String, _ vec: [Float], limit: Int, floor: Double) throws -> [Chunk] {
        let db = try SqliteDatabase(path: path)
        defer { db.close() }
        let rows = try db.query(
            """
            SELECT c.chunk_id, c.doc_id, c.title, c.body, e.embedding FROM chunk_embeddings e JOIN chunks c ON c.chunk_id = e.chunk_id
            LEFT JOIN custom_collections cc ON cc.id = c.collection_id WHERE (c.collection_id IS NULL OR cc.active = 1) AND c.chunk_id NOT GLOB 'boar-*'
            """,
            args: []
        ) { r in
            let sim = RagPure.cosine(vec, KnowledgeBase.fromBlob(r.blob(4)!))
            return Chunk(chunkId: r.string(0)!, docId: r.string(1)!, title: r.string(2) ?? "", body: r.string(3) ?? "", score: sim, matchType: .semantic, similarity: sim)
        }
        return Array(rows.stableSortedForTest { $0.score > $1.score }.filter { $0.score >= floor }.prefix(limit))
    }

    @Test func theMeaningSearchReturnsTheSamePassagesScoresAndTextAsRankingTheFullRows() throws {
        let tmp = try Fixtures.tempDir("kb-semantic")
        let path = try Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("kb.sqlite"), in: tmp)
        let kb = try KnowledgeBase(db: SqliteDatabase(path: path))
        var compared = 0
        for q in ["What is a black hole made of", "How do vaccines work", "photosynthesis in plants", "history of the Roman Empire"] {
            let vec = GoldenEmbedding.hashVec(q)
            for floor in [0.0, 0.2] {
                let expected = try Self.reference(path, vec, limit: 12, floor: floor)
                #expect(try kb.semanticSearch(vec, limit: 12, minSimilarity: floor) == expected, "\(q)")
                compared += expected.count
            }
        }
        #expect(compared > 0, "the fixture must have hits to compare")
    }

    @Test func nothingOverTheFloorReturnsNothing() throws {
        let tmp = try Fixtures.tempDir("kb-semantic-none")
        let kb = try KnowledgeBase(db: SqliteDatabase(path: Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("kb.sqlite"), in: tmp)))
        #expect(try kb.semanticSearch(GoldenEmbedding.hashVec("black hole"), limit: 6, minSimilarity: 1.01).isEmpty)
    }
}

extension Array {
    /// Kotlin's sortedBy: stable.
    func stableSortedForTest(by less: (Element, Element) -> Bool) -> [Element] {
        enumerated().sorted { a, b in less(a.element, b.element) ? true : (less(b.element, a.element) ? false : a.offset < b.offset) }.map(\.element)
    }
}
