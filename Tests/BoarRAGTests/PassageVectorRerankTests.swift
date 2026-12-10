import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// V24 (rag-search step 1, Dec 4): when every installed format-2 pack stores a vector for each passage (chunk_vecs) from
/// the app's own search model (meta.embeddingModelSha256), the search takes 24 passages, ranks them by the cosine of each
/// passage's own vector to the question and keeps the best topK. Nothing is embedded but the question. A pack without
/// chunk_vecs, or with another model's, keeps today's search (android PassageVectorRerankTest).
///
/// The fixture's vectors are synthetic: every passage points along axis 0 except the target, along axis 1, and the
/// question points along axis 1. So the target is the closest passage, and the others tie (they keep the pool's order).
@Suite struct PassageVectorRerankTests {
    static let dims = 384
    static let packId = "local-mini"
    static let question = "post-quantum signature schemes based on hash functions"
    static let r2 = SearchModelFloors.graniteR2Sha256

    static func axis(_ i: Int) -> Data {
        var d = Data(count: dims)
        d[i] = 127
        return d
    }

    static let toward1: @Sendable (String) async throws -> [Float] = { _ in
        var v = [Float](repeating: 0, count: dims)
        v[1] = 1
        return v
    }

    /// mini.sqlite labelled with `sha` as its search model; with chunk_vecs when `vectors` (the target along axis 1).
    static func pack(_ sha: String?, vectors: Bool, target: Int64? = nil, missing: Set<Int64> = [], id: String = packId) throws -> OpenPack {
        let dir = try Fixtures.tempDir("v24")
        let path = try Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("mini.sqlite"), in: dir)
        let db = try SqliteDatabase(path: path)
        try db.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('embeddingModelSha256', ?)", args: [.text(sha ?? "")])
        if vectors {
            try db.exec("CREATE TABLE chunk_vecs (chunk_id INTEGER PRIMARY KEY, scale REAL NOT NULL, vec BLOB NOT NULL)")
            for c in try db.query("SELECT id FROM chunks", args: [], map: { $0.long(0) }) where !missing.contains(c) {
                try db.execute("INSERT INTO chunk_vecs VALUES (?, ?, ?)", args: [.integer(c), .real(1.0 / 127), .blob(axis(c == target ? 1 : 0))])
            }
        }
        return .format2(id, try WikiPack.open(db: db, zstd: ZstdDecoder()))
    }

    static func wiki(_ p: OpenPack) -> WikiPack {
        if case .format2(_, let w) = p { return w }
        fatalError("not a format-2 pack")
    }

    static func retriever(_ packs: [OpenPack], kb: KnowledgeBase? = nil, floors: SearchModelFloors = .graniteR2) throws -> Retriever {
        let kb = try kb ?? KnowledgeBase(db: SqliteDatabase.inMemory())
        return Retriever(kb: kb, packs: { packs }, embed: toward1, lexicon: { PtLexicon.Lexicon([:]) }, floors: floors)
    }

    static func ids(_ r: [Chunk]) -> [String] { r.map(\.chunkId) }
    static func packChunk(_ c: Chunk) -> Int64 { Int64(c.chunkId.split(separator: ":").last!)! }

    /// Today's passages for the question at 24 (16 in this pack) (a pack without chunk_vecs), the pool V24 reranks.
    static func pool() async throws -> [Chunk] { try await retriever([pack(r2, vectors: false)]).retrieve(question, topK: 24) }

    @Test func theFixtureQuestionsPoolIsTodaysSearchAt24WiderThanThreeTimes4() async throws {
        // The mini pack has 16 passages for it: the pool's last is past anything a smaller pool (topK 4, 8 or 12) reads.
        let pool = try await Self.pool()
        #expect((13...24).contains(pool.count), "\(Self.ids(pool))")
    }

    @Test func withChunkVectorsFromTheAppsSearchModelThePassageClosestToTheQuestionComesFirst() async throws {
        let pool = try await Self.pool()
        let target = try #require(pool.last)
        let got = try await Self.retriever([Self.pack(Self.r2, vectors: true, target: Self.packChunk(target))]).retrieve(Self.question, topK: 4)
        // The pool's last passage leads; the rest tie and keep the pool's order.
        #expect(Self.ids([target] + pool.filter { $0 != target }.prefix(3)) == Self.ids(got))
    }

    @Test func thePassagesKeptAreThePoolsAsManyAsAsked() async throws {
        let pool = try await Self.pool()
        let target = pool[10]
        let got = try await Self.retriever([Self.pack(Self.r2, vectors: true, target: Self.packChunk(target))]).retrieve(Self.question, topK: 6)
        #expect(got.count == 6)
        #expect(Self.ids(got).allSatisfy { Self.ids(pool).contains($0) }, "\(Self.ids(got))")
        #expect(got.first?.chunkId == target.chunkId)
    }

    @Test func aPassageWithoutAStoredVectorGoesAfterTheScoredOnes() async throws {
        let pool = try await Self.pool()
        let target = try #require(pool.last), first = try #require(pool.first)
        let p = try Self.pack(Self.r2, vectors: true, target: Self.packChunk(target), missing: [Self.packChunk(first)])
        let got = try await Self.retriever([p]).retrieve(Self.question, topK: 4)
        #expect(Self.ids([target] + pool.filter { $0 != target && $0 != first }.prefix(3)) == Self.ids(got))
    }

    @Test func aKnowledgeBasePassageIsScoredByItsStoredEmbedding() async throws {
        let pool = try await Self.pool()
        let target = try #require(pool.last)
        let kb = try KnowledgeBase(db: SqliteDatabase.inMemory())
        // Cosine 0.95 to the question: under the target (1.0), over the pack's other passages (0).
        var v = [Float](repeating: 0, count: Self.dims)
        v[1] = 0.95; v[2] = 0.3122
        try kb.insertChunk(
            Chunk(chunkId: "kb-hash-1", docId: "kb-hash", title: "Hash-based signatures", body: "Hash-based signature schemes are post-quantum signature schemes built on hash functions."),
            embedding: v
        )
        let got = try await Self.retriever([Self.pack(Self.r2, vectors: true, target: Self.packChunk(target))], kb: kb).retrieve(Self.question, topK: 4)
        #expect(Array(Self.ids(got).prefix(2)) == [target.chunkId, "kb-hash-1"], "\(Self.ids(got))")
    }

    @Test func aPackWithoutChunkVectorsKeepsTodaysSearch() async throws {
        let pool = try await Self.pool()
        let today = try await Self.retriever([Self.pack(Self.r2, vectors: false)]).retrieve(Self.question, topK: 4)
        #expect(today.count == 4)
        // The fixture tells the two apart: today's 4 don't hold the pool's last passage, V24's lead with it.
        #expect(!Self.ids(today).contains(pool.last!.chunkId), "\(Self.ids(today))")
    }

    @Test func chunkVectorsFromAnotherSearchModelOrNoneNamedKeepTodaysSearch() async throws {
        let pool = try await Self.pool()
        let today = Self.ids(try await Self.retriever([Self.pack(Self.r2, vectors: false)]).retrieve(Self.question, topK: 4))
        let target = Self.packChunk(pool.last!)
        for sha in [SearchModelFloors.bgeSmallSha256, "", nil] as [String?] {
            let got = Self.ids(try await Self.retriever([Self.pack(sha, vectors: true, target: target)]).retrieve(Self.question, topK: 4))
            #expect(today == got, "pack model \(sha ?? "nil")")
        }
        // The app on bge-small, the pack's vectors from r2: not the question's model.
        let bgeToday = Self.ids(try await Self.retriever([Self.pack(Self.r2, vectors: false)], floors: .bgeSmall).retrieve(Self.question, topK: 4))
        let bgeWith = Self.ids(try await Self.retriever([Self.pack(Self.r2, vectors: true, target: target)], floors: .bgeSmall).retrieve(Self.question, topK: 4))
        #expect(bgeToday == bgeWith)
    }

    @Test func oneInstalledPackWithoutChunkVectorsKeepsTodaysSearchForEveryPack() async throws {
        let target = Self.packChunk(try await Self.pool().last!)
        let today = Self.ids(try await Self.retriever([Self.pack(Self.r2, vectors: false), Self.pack(Self.r2, vectors: false, id: "local-other")]).retrieve(Self.question, topK: 4))
        let mixed = Self.ids(try await Self.retriever([Self.pack(Self.r2, vectors: true, target: target), Self.pack(Self.r2, vectors: false, id: "local-other")]).retrieve(Self.question, topK: 4))
        #expect(today == mixed)
    }

    @Test func theRerankCanBeSwitchedOffToCompareWithTodaysSearch() async throws {
        let pool = try await Self.pool()
        let r = try Self.retriever([Self.pack(Self.r2, vectors: true, target: Self.packChunk(pool.last!))])
        let on = Self.ids(try await r.retrieve(Self.question, topK: 4))
        r.passageRerank = false
        let off = Self.ids(try await r.retrieve(Self.question, topK: 4))
        #expect(on != off)
        #expect(Self.ids(try await Self.retriever([Self.pack(Self.r2, vectors: false)]).retrieve(Self.question, topK: 4)) == off)
    }

    @Test func aPackKnowsWhetherItsChunkVectorsAreFromAGivenSearchModel() throws {
        #expect(Self.wiki(try Self.pack(Self.r2, vectors: true)).hasChunkVectorsFrom(Self.r2))
        #expect(!Self.wiki(try Self.pack(Self.r2, vectors: true)).hasChunkVectorsFrom(SearchModelFloors.bgeSmallSha256))
        #expect(!Self.wiki(try Self.pack("", vectors: true)).hasChunkVectorsFrom(""))
        #expect(!Self.wiki(try Self.pack(Self.r2, vectors: false)).hasChunkVectorsFrom(Self.r2))
    }

    /// A malformed pack (an imported one) with a passage row but no vector: the row is skipped, never a crash on every
    /// question (Kotlin reads them with `!!` inside runCatching).
    @Test func aPassageRowWithoutAVectorIsSkipped() throws {
        let dir = try Fixtures.tempDir("v24-null")
        let path = try Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("mini.sqlite"), in: dir)
        let db = try SqliteDatabase(path: path)
        try db.exec("CREATE TABLE chunk_vecs (chunk_id INTEGER PRIMARY KEY, scale REAL, vec BLOB)")
        let ids = try db.query("SELECT id FROM chunks LIMIT 2", args: [], map: { $0.long(0) })
        try db.execute("INSERT INTO chunk_vecs VALUES (?, ?, ?)", args: [.integer(ids[0]), .real(1.0 / 127), .blob(Self.axis(0))])
        try db.execute("INSERT INTO chunk_vecs VALUES (?, NULL, NULL)", args: [.integer(ids[1])])
        let wiki = try WikiPack.open(db: db, zstd: ZstdDecoder())
        #expect(Array(wiki.chunkVectors(ids).keys) == [ids[0]])

        let f1 = try SqliteDatabase.inMemory()
        try f1.exec("CREATE TABLE chunks (id INTEGER PRIMARY KEY, vec BLOB)")
        try f1.execute("INSERT INTO chunks VALUES (1, ?)", args: [.blob(Self.axis(0))])
        try f1.exec("INSERT INTO chunks VALUES (2, NULL)")
        #expect(Array(try Packs.format1Vectors(f1, [1, 2]).keys) == [1])
    }

    @Test func theSearchModelsFloorsNameTheModelSoEveryRetrieverTheAppBuildsChecksThePacksAgainstIt() {
        #expect(SearchModelFloors.forModel(Self.r2).modelSha256 == Self.r2)
        #expect(SearchModelFloors.forModel(SearchModelFloors.bgeSmallSha256).modelSha256 == SearchModelFloors.bgeSmallSha256)
    }
}
