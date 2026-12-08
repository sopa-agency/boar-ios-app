import BoarCore
import Foundation
import Synchronization

public struct CollectionDoc: Sendable, Equatable {
    public var title: String
    public var source: String
    public var body: String
    public init(title: String, source: String, body: String) { self.title = title; self.source = source; self.body = body }
}

/// The on-phone knowledge base (port of src/rag/db.ts + the searches of src/rag/retrieve.ts): an FTS5 table for
/// keyword search and float32 embeddings for semantic search, plus chat history, feedback, telemetry and user
/// collections. Same file and schema as the Expo app (files/SQLite/aoair_knowledge.db), so an upgrade keeps them.
public final class KnowledgeBase: Sendable {
    public struct Collection: Sendable, Equatable {
        public var id: String
        public var name: String
        public var sourceFilename: String?
        public var docCount: Int64
        public var chunkCount: Int64
        public var sizeBytes: Int64
        public var active: Bool
        public var createdAt: Int64
    }

    private let db: any SqlDatabase

    /// Every passage's embedding (BOAR's own left out, as the search leaves them out), in the order the search reads them.
    private struct Vectors: Sendable {
        var writes: Int64, dataVersion: Int64, ids: [String], collections: [String?], vecs: [[Float]]
    }

    /// The embeddings in memory; the lock is held while they are read, so a search that arrives meanwhile waits for them.
    private let held = Mutex<Vectors?>(nil)
    /// Bumped after every change to the passages through this object.
    private let writes = Atomic<Int64>(0)
    private let loads = Atomic<Int>(0)
    /// How many times the embeddings were read into memory (tests: a change reads them again, a search alone doesn't).
    public var vectorLoads: Int { loads.load(ordering: .relaxed) }

    public init(db: any SqlDatabase) throws {
        self.db = db
        try migrate()
    }

    private func migrate() throws {
        try db.exec(Self.schema)
        let columns = try db.query("PRAGMA table_info(chunks)") { try $0.string("name") }
        if !columns.contains("collection_id") {
            try db.exec("ALTER TABLE chunks ADD COLUMN collection_id TEXT REFERENCES custom_collections(id)")
        }
        // A file's parts and a collection's chunks are looked up by these (the files' cards, a source read whole, a
        // collection removed): without an index each is a scan of every chunk. After the ALTER, which adds the column.
        try db.exec("CREATE INDEX IF NOT EXISTS idx_chunks_doc ON chunks(doc_id); CREATE INDEX IF NOT EXISTS idx_chunks_collection ON chunks(collection_id);")
    }

    public func insertChunk(_ chunk: Chunk, embedding: [Float]) throws {
        try db.transaction {
            try db.execute(
                "INSERT OR REPLACE INTO chunks (chunk_id, doc_id, title, body, source, collection_id) VALUES (?, ?, ?, ?, ?, ?)",
                args: [.text(chunk.chunkId), .text(chunk.docId), .text(chunk.title), .text(chunk.body), SqlValue(chunk.source), SqlValue(chunk.collectionId)]
            )
            try db.execute(
                "INSERT OR REPLACE INTO chunks_fts (chunk_id, doc_id, title, body) VALUES (?, ?, ?, ?)",
                args: [.text(chunk.chunkId), .text(chunk.docId), .text(chunk.title), .text(chunk.body)]
            )
            try db.execute(
                "INSERT OR REPLACE INTO chunk_embeddings (chunk_id, embedding, dim) VALUES (?, ?, ?)",
                args: [.text(chunk.chunkId), .blob(Self.toBlob(embedding)), .integer(Int64(embedding.count))]
            )
        }
        changed()
    }

    /// Seed chunks (bundled corpus and corpus packs, not imported documents).
    public func seedChunkCount() throws -> Int64 {
        try db.query("SELECT COUNT(*) FROM chunks WHERE collection_id IS NULL\(Self.notBoar)") { $0.long(0) }.first ?? 0
    }

    public func hasChunk(_ chunkId: String) throws -> Bool {
        !(try db.query("SELECT 1 FROM chunks WHERE chunk_id = ?", args: [.text(chunkId)]) { _ in 1 }).isEmpty
    }

    public func chunkCount() throws -> Int64 {
        try db.query("SELECT COUNT(*) FROM chunks") { $0.long(0) }.first ?? 0
    }

    /// Deletes seed-corpus chunks (never user-imported ones) by id.
    public func deleteSeedChunks(_ ids: [String]) throws {
        if ids.isEmpty { return }
        let marks = ids.map { _ in "?" }.joined(separator: ", ")
        let seed = "SELECT chunk_id FROM chunks WHERE collection_id IS NULL AND chunk_id IN (\(marks))"
        let args = ids.map { SqlValue.text($0) }
        try db.transaction {
            try db.execute("DELETE FROM chunks_fts WHERE chunk_id IN (\(seed))", args: args)
            try db.execute("DELETE FROM chunk_embeddings WHERE chunk_id IN (\(seed))", args: args)
            try db.execute(seed.replacingOccurrences(of: "SELECT chunk_id FROM", with: "DELETE FROM"), args: args)
        }
        changed()
    }

    private static let globSpecials = Rx("[*?\\[\\]]")

    /// Deletes seed-corpus chunks whose id starts with `prefix` (GLOB: case-sensitive, "_" literal); returns how many.
    @discardableResult
    public func deleteSeedChunksWithPrefix(_ prefix: String) throws -> Int64 {
        let pattern = Self.globSpecials.replace(prefix, with: "") + "*"
        let seed = "SELECT chunk_id FROM chunks WHERE collection_id IS NULL AND chunk_id GLOB ?"
        let n = try db.transaction {
            try db.execute("DELETE FROM chunks_fts WHERE chunk_id IN (\(seed))", args: [.text(pattern)])
            try db.execute("DELETE FROM chunk_embeddings WHERE chunk_id IN (\(seed))", args: [.text(pattern)])
            return try db.execute(seed.replacingOccurrences(of: "SELECT chunk_id FROM", with: "DELETE FROM"), args: [.text(pattern)])
        }
        changed()
        return n
    }

    public func collections() throws -> [Collection] {
        try db.query("SELECT * FROM custom_collections ORDER BY created_at DESC") { r in
            Collection(
                id: try r.string("id")!, name: try r.string("name")!, sourceFilename: try r.string("source_filename"),
                docCount: try r.long("doc_count"), chunkCount: try r.long("chunk_count"), sizeBytes: try r.long("size_bytes"),
                active: try r.long("active") == 1, createdAt: try r.long("created_at")
            )
        }
    }

    /// The built-in library's articles, `limit` of them drawn by `seed` (android seedArticles, the same draw for the same
    /// seed through KotlinRandom): title and opening, never the user's files. The Daily Quiz's pool.
    public func seedArticles(seed: Int64, limit: Int) throws -> [(title: String, body: String)] {
        // Only the opening: the quiz shows an article's first sentence, and a few thousand bodies would be megabytes.
        let rows = try db.query(
            "SELECT title, substr(body, 1, 600) AS head FROM chunks WHERE collection_id IS NULL AND title IS NOT NULL\(Self.notBoar) ORDER BY chunk_id"
        ) { (title: try $0.string("title") ?? "", body: try $0.string("head") ?? "") }
        var rnd = KotlinRandom(seed: seed)
        return Array(rnd.shuffled(rows.filter { !$0.title.unicodeScalars.allSatisfy(\.properties.isWhitespace) }).prefix(limit))
    }

    public func createCollection(
        id: String, name: String, sourceFilename: String?, docCount: Int64, chunkCount: Int64, sizeBytes: Int64,
        now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) throws {
        try db.execute(
            "INSERT INTO custom_collections (id, name, source_filename, doc_count, chunk_count, size_bytes, active, created_at) VALUES (?, ?, ?, ?, ?, ?, 1, ?)",
            args: [.text(id), .text(name), SqlValue(sourceFilename), .integer(docCount), .integer(chunkCount), .integer(sizeBytes), .integer(now)]
        )
    }

    /// getCollectionDocs: each distinct passage of a collection, in chunk order. Cards (OwnFiles.card) stay out: they're
    /// BOAR's index of a file, and a re-imported export would turn them into the user's text.
    public func collectionDocs(_ id: String) throws -> [CollectionDoc] {
        try db.query(
            "SELECT DISTINCT title, body, source FROM chunks WHERE collection_id = ? AND chunk_id NOT LIKE '%\(OwnFiles.cardSuffix)' ORDER BY chunk_id",
            args: [.text(id)]
        ) { r in
            CollectionDoc(title: try r.string("title")!, source: try r.string("source") ?? "", body: try r.string("body")!)
        }
    }

    /// One document's parts (the built-in library's, or a file in Personal Files), for reading it whole (SourceArticle).
    public func docParts(_ docId: String) throws -> [Chunk] {
        // Not the file's card (OwnFiles.card): it describes the file, it isn't part of its text.
        try db.query(
            "SELECT chunk_id, doc_id, title, body, source, collection_id FROM chunks WHERE doc_id = ? AND chunk_id NOT LIKE '%\(OwnFiles.cardSuffix)'",
            args: [.text(docId)]
        ) { r in
            Chunk(chunkId: r.string(0)!, docId: r.string(1)!, title: r.string(2) ?? "", body: r.string(3) ?? "", source: r.string(4), collectionId: r.string(5))
        }
    }

    /// A document's part with its embedding (nil when it has none), for `MoreOfArticle`.
    public struct DocPart: Sendable {
        public var chunkId: String
        public var body: String
        public var source: String?
        public var embedding: [Float]?
    }

    /// Every part of `docId` in the order they were stored (the opening first), each with its embedding (`MoreOfArticle`,
    /// Read more sources); never the file's card (as `docParts`).
    public func docPartsWithEmbeddings(_ docId: String) throws -> [DocPart] {
        try db.query(
            """
            SELECT c.chunk_id, c.body, c.source, e.embedding FROM chunks c LEFT JOIN chunk_embeddings e ON e.chunk_id = c.chunk_id
            WHERE c.doc_id = ? AND c.chunk_id NOT LIKE '%\(OwnFiles.cardSuffix)' ORDER BY c.rowid
            """,
            args: [.text(docId)]
        ) { r in DocPart(chunkId: r.string(0)!, body: r.string(1) ?? "", source: r.string(2), embedding: r.blob(3).map { Self.fromBlob($0) }) }
    }

    public func setCollectionActive(_ id: String, _ active: Bool) throws {
        try db.execute("UPDATE custom_collections SET active = ? WHERE id = ?", args: [.integer(active ? 1 : 0), .text(id)])
    }

    public struct EraseError: Error, CustomStringConvertible {
        public var description: String { "the write-ahead log couldn't be emptied: a reader holds it" }
    }

    /// Every Personal Files collection erased so its text can't be read back from the database file (Forgot PIN): pages
    /// freed are overwritten (secure_delete), the search index is merged so the deleted words leave its segments, and the
    /// write-ahead log is emptied.
    public func eraseAllCollections() throws {
        try db.exec("PRAGMA secure_delete = ON")
        do {
            for c in try collections() { try deleteCollection(c.id) }
            try db.exec("INSERT INTO chunks_fts(chunks_fts) VALUES('optimize')")
        } catch {
            try? db.exec("PRAGMA secure_delete = OFF")
            throw error
        }
        try db.exec("PRAGMA secure_delete = OFF")
        // The log must really be emptied: a checkpoint blocked by a reader reports busy (its first column) instead of
        // failing. Retried for a moment; still busy, the erase fails, and Forgot PIN keeps the PIN.
        for _ in 0..<30 {
            let busy = try db.query("PRAGMA wal_checkpoint(TRUNCATE)") { $0.long(0) }.first ?? 0
            if busy == 0 { return }
            usleep(100_000)
        }
        throw EraseError()
    }

    public func deleteCollection(_ id: String) throws {
        let rows = "SELECT chunk_id FROM chunks WHERE collection_id = ?"
        try db.transaction {
            try db.execute("DELETE FROM chunk_embeddings WHERE chunk_id IN (\(rows))", args: [.text(id)])
            try db.execute("DELETE FROM chunks_fts WHERE chunk_id IN (\(rows))", args: [.text(id)])
            try db.execute("DELETE FROM chunks WHERE collection_id = ?", args: [.text(id)])
            try db.execute("DELETE FROM custom_collections WHERE id = ?", args: [.text(id)])
        }
        changed()
    }

    /// BM25 keyword search over the question's content words, gated by term coverage (no numeric bm25 floor:
    /// its scale depends on the corpus). Hits carry their real similarity when they have an embedding. `ownOnly`: the
    /// user's collections only.
    public func lexicalSearch(_ query: String, queryVec: [Float], limit: Int, ownOnly: Bool = false) throws -> [Chunk] {
        guard let lq = RagPure.buildLexicalQuery(query) else { return [] }
        let rows = try db.query(
            """
            SELECT f.chunk_id, f.doc_id, f.title, f.body, bm25(chunks_fts) AS rank, e.embedding, c.collection_id
            FROM chunks_fts f
            JOIN chunks c ON c.chunk_id = f.chunk_id
            LEFT JOIN chunk_embeddings e ON e.chunk_id = f.chunk_id
            LEFT JOIN custom_collections cc ON cc.id = c.collection_id
            WHERE chunks_fts MATCH ? AND (c.collection_id IS NULL OR cc.active = 1)\(ownOnly ? Self.ownOnlyClause : "")\(Self.notBoarC)
            ORDER BY rank LIMIT ?
            """,
            args: [.text(lq.match), .integer(Int64(limit * Self.lexicalCandidateMultiplier))]
        ) { r in
            Chunk(
                chunkId: r.string(0)!, docId: r.string(1)!, title: r.string(2) ?? "", body: r.string(3) ?? "",
                collectionId: r.string(6), score: -r.double(4), matchType: .lexical,
                similarity: r.blob(5).map { RagPure.cosine(queryVec, Self.fromBlob($0)) }
            )
        }
        return Array(RagPure.filterByTermCoverage(rows, lq.terms).prefix(max(0, limit)))
    }

    /// Brute-force cosine search over the stored embeddings, with a similarity floor (minSemanticSimilarity by default).
    /// `ownOnly`: the user's collections only. The embeddings are held in memory (`warmUp`, or the first search), as a
    /// pack's lead vectors are: reading them from the database on every search was most of this scan's time (F3: 122 ms
    /// an English question, 210 ms a Portuguese one). Any change to the passages reads them again; whether a collection
    /// is switched on is read on each search.
    public func semanticSearch(
        _ queryVec: [Float], limit: Int, minSimilarity: Double = RagPure.minSemanticSimilarity, ownOnly: Bool = false
    ) throws -> [Chunk] {
        guard let v = try vectors() else { return try semanticSearchSql(queryVec, limit: limit, minSimilarity: minSimilarity, ownOnly: ownOnly) }
        let active = Set(try db.query("SELECT id FROM custom_collections WHERE active = 1", args: []) { $0.string(0)! })
        var scored: [(String, Double)] = []
        for i in v.ids.indices {
            let c = v.collections[i]
            if let c { if !active.contains(c) { continue } } else if ownOnly { continue }
            scored.append((v.ids[i], RagPure.cosine(queryVec, v.vecs[i])))
        }
        return try keptPassages(scored, limit: limit, minSimilarity: minSimilarity)
    }

    /// `semanticSearch` on the database: a knowledge base too large to hold in memory.
    private func semanticSearchSql(_ queryVec: [Float], limit: Int, minSimilarity: Double, ownOnly: Bool) throws -> [Chunk] {
        // Ranked on the ids and embeddings alone; only the passages kept are read whole. Reading every passage's title and
        // body on each search (thousands of rows, a few MB of text) was a large part of this scan's time.
        let scored = try db.query(
            """
            SELECT c.chunk_id, e.embedding
            FROM chunk_embeddings e
            JOIN chunks c ON c.chunk_id = e.chunk_id
            LEFT JOIN custom_collections cc ON cc.id = c.collection_id
            WHERE (c.collection_id IS NULL OR cc.active = 1)\(ownOnly ? Self.ownOnlyClause : "")\(Self.notBoarC)
            """,
            args: []
        ) { r in (r.string(0)!, RagPure.cosine(queryVec, Self.fromBlob(r.blob(1)!))) }
        return try keptPassages(scored, limit: limit, minSimilarity: minSimilarity)
    }

    private func keptPassages(_ scored: [(String, Double)], limit: Int, minSimilarity: Double) throws -> [Chunk] {
        let kept = Array(scored.stableSorted { $0.1 > $1.1 }.filter { $0.1 >= minSimilarity }.prefix(max(0, limit)))
        if kept.isEmpty { return [] }
        var rows: [String: (String, String, String)] = [:]
        for (id, doc, title, body) in try db.query(
            "SELECT chunk_id, doc_id, title, body FROM chunks WHERE chunk_id IN (\(kept.map { _ in "?" }.joined(separator: ",")))",
            args: kept.map { .text($0.0) }, map: { ($0.string(0)!, $0.string(1)!, $0.string(2) ?? "", $0.string(3) ?? "") }
        ) { rows[id] = (doc, title, body) }
        return kept.compactMap { (id, sim) in
            rows[id].map { Chunk(chunkId: id, docId: $0.0, title: $0.1, body: $0.2, score: sim, matchType: .semantic, similarity: sim) }
        }
    }

    /// SQLite's count of changes made by other connections to the file (an evaluation runner's own connection, say).
    private func dataVersion() -> Int64 { ((try? db.query("PRAGMA data_version", args: []) { $0.long(0) }) ?? []).first ?? 0 }

    private func changed() { writes.add(1, ordering: .sequentiallyConsistent) }

    /// The embeddings in memory, read again after a change; nil when there are too many to hold (the search reads the database).
    private func vectors() throws -> Vectors? {
        let w = writes.load(ordering: .sequentiallyConsistent)
        let dv = dataVersion()
        return try held.withLock { held -> Vectors? in
            if let h = held, h.writes == w, h.dataVersion == dv { return h }
            let n = try db.query("SELECT COUNT(*) FROM chunk_embeddings", args: []) { $0.long(0) }.first ?? 0
            if n > Self.maxHeldVectors { held = nil; return nil }
            var ids: [String] = [], collections: [String?] = [], vecs: [[Float]] = []
            ids.reserveCapacity(Int(n)); collections.reserveCapacity(Int(n)); vecs.reserveCapacity(Int(n))
            // The same join as the search's, without its filters, in the same order (a scan of chunk_embeddings): equal
            // similarities keep the order they had.
            _ = try db.query(
                """
                SELECT c.chunk_id, c.collection_id, e.embedding
                FROM chunk_embeddings e
                JOIN chunks c ON c.chunk_id = e.chunk_id
                WHERE 1\(Self.notBoarC) ORDER BY e.rowid
                """,
                args: []
            ) { r -> Int in
                ids.append(r.string(0)!); collections.append(r.string(1)); vecs.append(Self.fromBlob(r.blob(2)!))
                return 0
            }
            loads.add(1, ordering: .relaxed)
            // Tagged with the counts read before the read: a change during it reads them again on the next search.
            let v = Vectors(writes: w, dataVersion: dv, ids: ids, collections: collections, vecs: vecs)
            held = v
            return v
        }
    }

    /// Reads the embeddings into memory now (when the app opens), not on the first search; idempotent.
    public func warmUp() throws { _ = try vectors() }

    /// The documents of the switched-on collections, oldest collection first, with their file's name (the part's source)
    /// and their part count, cards left out (OwnFiles).
    public func ownFiles() throws -> [OwnFiles.File] {
        try db.query(
            """
            SELECT c.doc_id, MIN(c.source) AS name, SUM(CASE WHEN c.chunk_id LIKE '%\(OwnFiles.cardSuffix)' THEN 0 ELSE 1 END) AS parts
            FROM chunks c JOIN custom_collections cc ON cc.id = c.collection_id
            WHERE cc.active = 1
            GROUP BY c.doc_id ORDER BY MIN(cc.created_at), c.doc_id
            """,
            args: []
        ) { r in OwnFiles.File(docId: r.string(0)!, name: r.string(1) ?? r.string(0)!, parts: Int(r.long(2))) }
    }

    /// Each document's opening part ("<doc>-c0"), in `docIds`' order.
    public func openingParts(_ docIds: [String]) throws -> [Chunk] {
        if docIds.isEmpty { return [] }
        let ids = docIds.map { "\($0)-c0" }
        let rows = try db.query(
            "SELECT chunk_id, doc_id, title, body, source, collection_id FROM chunks WHERE chunk_id IN (\(ids.map { _ in "?" }.joined(separator: ", ")))",
            args: ids.map { .text($0) }
        ) { r in Chunk(chunkId: r.string(0)!, docId: r.string(1)!, title: r.string(2) ?? "", body: r.string(3) ?? "", source: r.string(4), collectionId: r.string(5)) }
        var byId: [String: Chunk] = [:]
        for c in rows { byId[c.chunkId] = c }
        return ids.compactMap { byId[$0] }
    }

    /// The stored embeddings of these passages, for those that have one (the passage rerank, PassageRerank).
    public func embeddings(_ chunkIds: [String]) throws -> [String: [Float]] {
        var seen = Set<String>(), ids: [String] = []
        for i in chunkIds where seen.insert(i).inserted { ids.append(i) }
        if ids.isEmpty { return [:] }
        var out: [String: [Float]] = [:]
        for (id, v) in try db.query(
            "SELECT chunk_id, embedding FROM chunk_embeddings WHERE chunk_id IN (\(ids.map { _ in "?" }.joined(separator: ",")))",
            args: ids.map { SqlValue.text($0) }, map: { ($0.string(0)!, Self.fromBlob($0.blob(1)!)) }
        ) { out[id] = v }
        return out
    }

    /// The parts of `docIds` (one file's documents), closest to `queryVec` first, with no similarity floor: the question
    /// named the file.
    public func rankWithin(_ docIds: [String], queryVec: [Float], limit: Int) throws -> [Chunk] {
        if docIds.isEmpty { return [] }
        let scored = try db.query(
            """
            SELECT c.chunk_id, c.doc_id, c.title, c.body, c.source, c.collection_id, e.embedding
            FROM chunks c JOIN chunk_embeddings e ON e.chunk_id = c.chunk_id
            WHERE c.doc_id IN (\(docIds.map { _ in "?" }.joined(separator: ", "))) AND c.chunk_id NOT LIKE '%\(OwnFiles.cardSuffix)'
            """,
            args: docIds.map { .text($0) }
        ) { r in
            let sim = RagPure.cosine(queryVec, Self.fromBlob(r.blob(6)!))
            return Chunk(
                chunkId: r.string(0)!, docId: r.string(1)!, title: r.string(2) ?? "", body: r.string(3) ?? "", source: r.string(4), collectionId: r.string(5),
                score: sim, matchType: .semantic, similarity: sim
            )
        }
        return Array(scored.stableSorted { $0.score > $1.score }.prefix(max(0, limit)))
    }

    /// BOAR's own passages (BoarPack) closest to the question, by meaning and by keyword, each with its similarity and its
    /// source ("BOAR Guide", "BOAR FAQ, written by Amandita"). No floor here: BoarPack.rank applies its own.
    public func boarSearch(_ query: String, queryVec: [Float], limit: Int) throws -> [Chunk] {
        let semantic = try db.query(
            "SELECT c.chunk_id, c.doc_id, c.title, c.body, c.source, e.embedding FROM chunks c JOIN chunk_embeddings e ON e.chunk_id = c.chunk_id WHERE c.collection_id IS NULL AND c.chunk_id GLOB '\(BoarPack.prefix)*'",
            args: []
        ) { r in
            let sim = RagPure.cosine(queryVec, Self.fromBlob(r.blob(5)!))
            return Chunk(chunkId: r.string(0)!, docId: r.string(1)!, title: r.string(2) ?? "", body: r.string(3) ?? "", source: r.string(4), score: sim, matchType: .semantic, similarity: sim)
        }
        var lexical = Set<String>()
        if let lq = RagPure.buildLexicalQuery(query) {
            lexical = Set(try db.query(
                "SELECT f.chunk_id FROM chunks_fts f JOIN chunks c ON c.chunk_id = f.chunk_id WHERE chunks_fts MATCH ? AND c.collection_id IS NULL AND c.chunk_id GLOB '\(BoarPack.prefix)*' LIMIT ?",
                args: [.text(lq.match), .integer(Int64(limit * Self.lexicalCandidateMultiplier))]
            ) { r in r.string(0)! })
        }
        // A keyword hit counts as a hybrid hit: the question names what the passage is about.
        func rank(_ c: Chunk) -> Double { (c.similarity ?? 0.0) + (c.matchType == .hybrid ? 0.05 : 0.0) }
        let marked = semantic.map { c -> Chunk in
            var c = c
            if lexical.contains(c.chunkId) { c.matchType = .hybrid }
            return c
        }
        return Array(marked.stableSorted { rank($0) > rank($1) }.prefix(max(0, limit)))
    }

    /// Makes BOAR's passages in the index exactly `passages`: removes the ones the app no longer ships (an older text),
    /// embeds the missing ones. Returns how many it embedded; an empty vector (no search model yet) stops it.
    public func syncBoar(_ passages: [BoarPack.Passage], embed: (String) async throws -> [Float]) async throws -> Int {
        let want = Set(passages.map(\.id))
        let have = Set(try db.query("SELECT chunk_id FROM chunks WHERE collection_id IS NULL AND chunk_id GLOB '\(BoarPack.prefix)*'", args: []) { r in r.string(0)! })
        let gone = have.subtracting(want)
        if !gone.isEmpty { try deleteSeedChunks(Array(gone)) }
        var n = 0
        for p in passages where !have.contains(p.id) {
            let v = try await embed("\(p.title)\n\(p.body)")
            if v.isEmpty { return n }
            try insertChunk(Chunk(chunkId: p.id, docId: p.id, title: p.title, body: p.body, source: p.source), embedding: v)
            n += 1
        }
        return n
    }

    /// BOAR's own passages stay out of everything but `boarSearch`: the search, the seed count, the Daily Quiz.
    private static let notBoar = " AND chunk_id NOT GLOB 'boar-*'"
    private static let notBoarC = " AND c.chunk_id NOT GLOB 'boar-*'"

    /// Keeps a search to the user's own collections (the active ones, as the rest of the WHERE says).
    private static let ownOnlyClause = " AND c.collection_id IS NOT NULL"

    /// Extra BM25 candidates so the coverage gate has something to choose from.
    public static let lexicalCandidateMultiplier = 4
    /// Embeddings held in memory at most (384 floats each: 50 K is about 77 MB); a larger knowledge base is searched on disk.
    public static let maxHeldVectors: Int64 = 50_000
    public static let file = "SQLite/aoair_knowledge.db"

    /// float32, little-endian (what the Expo app stored).
    public static func toBlob(_ v: [Float]) -> Data {
        var d = Data(capacity: v.count * 4)
        for f in v {
            var bits = f.bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { d.append(contentsOf: $0) }
        }
        return d
    }

    public static func fromBlob(_ b: Data) -> [Float] {
        let n = b.count / 4
        return b.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            (0..<n).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))) }
        }
    }

    private static let schema = """
        PRAGMA journal_mode = WAL;
        CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(chunk_id UNINDEXED, doc_id UNINDEXED, title, body);
        CREATE TABLE IF NOT EXISTS chunks (chunk_id TEXT PRIMARY KEY, doc_id TEXT NOT NULL, title TEXT, body TEXT NOT NULL, source TEXT);
        CREATE TABLE IF NOT EXISTS chunk_embeddings (chunk_id TEXT PRIMARY KEY REFERENCES chunks(chunk_id), embedding BLOB NOT NULL, dim INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS chat_sessions (id TEXT PRIMARY KEY, title TEXT NOT NULL, summary TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS chat_messages (id TEXT PRIMARY KEY, session_id TEXT NOT NULL REFERENCES chat_sessions(id), role TEXT NOT NULL, text TEXT NOT NULL, created_at INTEGER NOT NULL);
        CREATE INDEX IF NOT EXISTS idx_chat_messages_session ON chat_messages(session_id, created_at);
        CREATE TABLE IF NOT EXISTS answer_feedback (message_id TEXT PRIMARY KEY REFERENCES chat_messages(id), rating TEXT NOT NULL, created_at INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS execution_telemetry (
          id TEXT PRIMARY KEY, created_at INTEGER NOT NULL, model_id TEXT, task_type TEXT,
          adaptive_routing_used INTEGER NOT NULL DEFAULT 0, reason_codes TEXT, retrieval_used INTEGER, model_switches INTEGER,
          cross_message_model_switch INTEGER, model_residency TEXT, model_load_ms REAL, ttft_ms REAL, generation_latency_ms REAL,
          total_latency_ms REAL, tokens_generated INTEGER, tok_per_sec REAL, peak_rss_bytes INTEGER, outcome TEXT, error_message TEXT);
        CREATE INDEX IF NOT EXISTS idx_execution_telemetry_created ON execution_telemetry(created_at DESC);
        CREATE TABLE IF NOT EXISTS custom_collections (
          id TEXT PRIMARY KEY, name TEXT NOT NULL, source_filename TEXT, doc_count INTEGER NOT NULL DEFAULT 0,
          chunk_count INTEGER NOT NULL DEFAULT 0, size_bytes INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1, created_at INTEGER NOT NULL);
        """
}
