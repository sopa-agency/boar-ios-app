import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// Fix A (android d919dd1a, t9 1706, measured 30 Nov on the F3): on cp-enwiki-core the format-1 query joined every FTS
/// match to `chunks` (body and vec, ~300k rows, 3 GB read) before keeping the best 400, 29-34 s per question. The ranking
/// now happens inside FTS and only the 400 are joined. The rows and their order must not change (PacksRankFirstTest.kt).
struct PacksRankFirstTests {
    /// The query as it was before fix A, kept here as the reference for the rows and their order.
    private static let before = """
        SELECT c.id, c.title, c.body, c.vec, bm25(chunks_fts) AS rank, c.source
        FROM chunks_fts f JOIN chunks c ON c.id = f.rowid
        WHERE chunks_fts MATCH ? ORDER BY rank LIMIT ?
        """

    /// A small deterministic generator (android uses java.util.Random(7); only "many matches" matters here).
    private struct Lcg { var s: UInt64; mutating func next(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(n)) } }

    /// A format-1 pack with more matches than `Packs.packCandidates`, so the cut at 400 decides what comes back.
    private func bigPack(_ dir: URL) throws -> SqliteDatabase {
        let db = try SqliteDatabase(path: dir.appendingPathComponent("big.sqlite").path)
        try db.exec("CREATE TABLE chunks(id INTEGER PRIMARY KEY, title TEXT, body TEXT, source TEXT, scale REAL, vec BLOB)")
        try db.exec("CREATE VIRTUAL TABLE chunks_fts USING fts5(title, body, content='chunks', content_rowid='id')")
        let words = ["mozi", "love", "universal", "view", "harm", "principle", "river", "stone"]
        var rnd = Lcg(s: 7)
        try db.transaction {
            for i in 1...1500 {
                let body = (0..<(8 + rnd.next(30))).map { _ in words[rnd.next(words.count)] }.joined(separator: " ") + " passage \(i)"
                let vec = Data((0..<384).map { _ in UInt8(truncatingIfNeeded: rnd.next(255) - 127) })
                try db.execute("INSERT INTO chunks(id, title, body, source, scale, vec) VALUES (?, ?, ?, ?, 1.0, ?)", args: [
                    .integer(Int64(i)), .text("Article \(i % 97)"), .text(body), i % 5 == 0 ? .text("Wikipedia — https://example.org/\(i)") : .null, .blob(vec),
                ])
            }
        }
        try db.exec("INSERT INTO chunks_fts(chunks_fts) VALUES('rebuild')")
        return db
    }

    /// A database that records each pack query's SQL and its (id, rank) rows, or runs `replace` in place of it.
    private final class Recording: SqlDatabase, @unchecked Sendable {
        let db: any SqlDatabase
        let replace: String?
        var sqls: [String] = []
        var rows: [[Pair]] = []
        struct Pair: Equatable { var id: Int64; var rank: Double }
        init(_ db: any SqlDatabase, replace: String? = nil) { self.db = db; self.replace = replace }
        func query<T>(_ sql: String, args: [SqlValue], map: (SqlRow) throws -> T) throws -> [T] {
            let pack = sql.contains("chunks_fts MATCH")
            let run = pack ? (replace ?? sql) : sql
            var ids: [Pair] = []
            let out = try db.query(run, args: args) { row in ids.append(Pair(id: row.long(0), rank: row.double(4))); return try map(row) }
            if pack { sqls.append(run); rows.append(ids) }
            return out
        }
        func execute(_ sql: String, args: [SqlValue]) throws -> Int64 { try db.execute(sql, args: args) }
        func exec(_ script: String) throws { try db.exec(script) }
        func lastInsertRowid() -> Int64 { db.lastInsertRowid() }
        func transaction<T>(_ block: () throws -> T) throws -> T { try db.transaction(block) }
        func close() { db.close() }
    }

    @Test func theKeptRowsAndTheirOrderAreTheSameAsBeforeFixA() throws {
        let dir = try Fixtures.tempDir("rank-first")
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = try bigPack(dir)
        defer { db.close() }
        for q in ["Explain Mozi's views on universal love.", "What is the harm principle?", "river stone"] {
            let lq = try #require(RagPure.buildLexicalQuery(q))
            let ref = try db.query(Self.before, args: [.text(lq.match), .integer(Int64(Packs.packCandidates))]) { Recording.Pair(id: $0.long(0), rank: $0.double(4)) }
            let matches = try db.query("SELECT count(*) FROM chunks_fts WHERE chunks_fts MATCH ?", args: [.text(lq.match)]) { $0.long(0) }.first ?? 0
            #expect(matches > Int64(Packs.packCandidates), "\(q) matches more rows than the cut")
            let vec = GoldenEmbedding.hashVec(q)
            let now = Recording(db)
            let r = try Packs.searchFormat1(now, packId: "local-fixture", query: q, queryVec: vec, limit: 8)
            #expect(now.rows == [ref], "ids and rank order: \(q)")
            // The lists built from them, against the same lists built from the old rows.
            let old = try Packs.searchFormat1(Recording(db, replace: Self.before), packId: "local-fixture", query: q, queryVec: vec, limit: 8)
            #expect(old.lexical == r.lexical, "lexical: \(q)")
            #expect(old.semantic == r.semantic, "semantic: \(q)")
        }
    }

    @Test func theLimitSitsInsideTheFtsSubqueryBeforeTheJoinToChunks() throws {
        let dir = try Fixtures.tempDir("rank-first-sql")
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = try bigPack(dir)
        defer { db.close() }
        let rec = Recording(db)
        _ = try Packs.searchFormat1(rec, packId: "local-fixture", query: "Mozi universal love", queryVec: GoldenEmbedding.hashVec("x"), limit: 8)
        let sql = try #require(rec.sqls.first).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let inner = try #require(sql.range(of: "(SELECT rowid AS id, bm25(chunks_fts) AS rank FROM chunks_fts WHERE chunks_fts MATCH ? ORDER BY rank LIMIT ?)"), "the ranking and its LIMIT run inside FTS: \(sql)")
        let join = try #require(sql.range(of: "JOIN chunks"))
        #expect(join.lowerBound > inner.upperBound, "chunks is joined after the cut: \(sql)")
    }
}
