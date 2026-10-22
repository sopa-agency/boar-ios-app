import BoarCore
import BoarRAG
import Foundation
import Testing

/// A prebuilt seed index merged into a knowledge base that may already hold documents and seed rows (KbSnapshotTest.kt).
@Suite struct KbSnapshotTests {
    private func vec(_ x: Float...) -> [Float] { x }

    private func snapshot(dims: Int = 3) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "kb-snapshot-\(UUID().uuidString).db")
        let db = try SqliteDatabase(path: url.path(percentEncoded: false))
        let kb = try KnowledgeBase(db: db)
        try kb.insertChunk(Chunk(chunkId: "wiki-min-monsoon", docId: "wiki-min-monsoon", title: "Monsoon", body: "A monsoon is a seasonal change in wind and rain.", source: "Wikipedia"),
                           embedding: (0..<dims).map { $0 == 1 ? 1 : 0 })
        try kb.insertChunk(Chunk(chunkId: "wiki-min-season", docId: "wiki-min-season", title: "Season", body: "Seasons come from the tilt of Earth's axis.", source: "Wikipedia"),
                           embedding: (0..<dims).map { $0 == 0 ? 1 : 0 })
        try kb.createCollection(id: "notes", name: "My notes", sourceFilename: "notes.md", docCount: 1, chunkCount: 1, sizeBytes: 10)
        try kb.insertChunk(Chunk(chunkId: "doc-1", docId: "doc-1", title: "Private", body: "Someone's private note.", collectionId: "notes"),
                           embedding: Array(repeating: 0.5, count: dims))
        db.close()
        return url
    }

    @Test func seedRowsAreAddedOnceDocumentsAndExistingRowsStayAsTheyWere() throws {
        let kb = try KnowledgeBase(db: SqliteDatabase.inMemory())
        try kb.createCollection(id: "mine", name: "Mine", sourceFilename: "mine.txt", docCount: 1, chunkCount: 1, sizeBytes: 5)
        try kb.insertChunk(Chunk(chunkId: "user-1", docId: "user-1", title: "My file", body: "Black Sea trip notes.", collectionId: "mine"), embedding: vec(0, 0, 1))
        try kb.insertChunk(Chunk(chunkId: "wiki-min-season", docId: "wiki-min-season", title: "Season", body: "Kept: already indexed here.", source: "Wikipedia"), embedding: vec(1, 0, 0))

        let added = try kb.importSnapshot(path: try snapshot().path(percentEncoded: false), dims: 3)

        #expect(added == 1) // the monsoon row; the season row was already here, the snapshot's own document is not seed
        #expect(try kb.seedChunkCount() == 2)
        #expect(try kb.chunkCount() == 3)
        #expect(try kb.lexicalSearch("What is a monsoon wind and rain?", queryVec: vec(0, 1, 0), limit: 5).map(\.chunkId) == ["wiki-min-monsoon"])
        #expect(try kb.semanticSearch(vec(0, 1, 0), limit: 5).first?.chunkId == "wiki-min-monsoon")
        #expect(try kb.hasChunk("user-1"))
        #expect(try kb.importSnapshot(path: try snapshot().path(percentEncoded: false), dims: 3) == 0) // a second import adds nothing
    }

    @Test func aFileThatIsNotASnapshotOfThisEmbeddingSizeIsRefused() throws {
        let kb = try KnowledgeBase(db: SqliteDatabase.inMemory())
        #expect(throws: KnowledgeBase.NotASnapshot.self) { try kb.importSnapshot(path: try snapshot(dims: 4).path(percentEncoded: false), dims: 3) }
        let other = FileManager.default.temporaryDirectory.appending(path: "not-a-kb-\(UUID().uuidString).db")
        let db = try SqliteDatabase(path: other.path(percentEncoded: false))
        try db.exec("CREATE TABLE t (x)")
        db.close()
        #expect(throws: KnowledgeBase.NotASnapshot.self) { try kb.importSnapshot(path: other.path(percentEncoded: false), dims: 3) }
        #expect(try kb.chunkCount() == 0)
    }

    /// The published kb-index-research snapshot (workspace copy, skipped when absent) merges whole and covers the bundled
    /// corpus's ids, so the seeder finds those articles already indexed.
    @Test func thePublishedResearchSnapshotCoversTheBundledCorpus() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let snap = root.appending(path: "../artifacts/kb-snapshot/kb-index-research.db").standardizedFileURL
        guard FileManager.default.fileExists(atPath: snap.path(percentEncoded: false)) else { return }
        let kb = try KnowledgeBase(db: SqliteDatabase.inMemory())
        #expect(try kb.importSnapshot(path: snap.path(percentEncoded: false), dims: 384) == 5300)
        let corpus = try String(contentsOf: root.appending(path: "App/Resources/Data/corpus.json"), encoding: .utf8)
        let ids = try SeedCorpus.docs(collectionId: SeedCorpus.builtin, json: corpus).map(\.id)
        let missing = try ids.filter { try !kb.hasChunk($0) }
        #expect(ids.count - missing.count == 300)
        #expect(missing.allSatisfy { $0.hasPrefix("wiki-min-") })
    }
}
