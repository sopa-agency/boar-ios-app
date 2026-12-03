import BoarCore
import BoarRAG
import Foundation
import Testing

/// The search's speed fixes (F3 profile, 2 Dec 2026), each with the same sources in the same order: the warm-up when the
/// app opens, one search's two passes sharing what they both compute, the knowledge base's embeddings in memory, and
/// another language's pack not searched when the question's own language fills the places (SearchSpeedTest.kt).
@Suite struct SearchSpeedTests {
    /// Counts the statements that match `counted`, forwarding everything.
    final class CountingSql: SqlDatabase, @unchecked Sendable {
        private let inner: any SqlDatabase
        private let counted: @Sendable (String) -> Bool
        private let lock = NSLock()
        private var _n = 0
        var n: Int {
            get { lock.withLock { _n } }
            set { lock.withLock { _n = newValue } }
        }

        init(_ inner: any SqlDatabase, _ counted: @escaping @Sendable (String) -> Bool = { _ in true }) {
            self.inner = inner; self.counted = counted
        }

        private func count(_ sql: String) { if counted(sql) { lock.withLock { _n += 1 } } }

        func query<T>(_ sql: String, args: [SqlValue], map: (SqlRow) throws -> T) throws -> [T] {
            count(sql)
            return try inner.query(sql, args: args, map: map)
        }

        @discardableResult func execute(_ sql: String, args: [SqlValue]) throws -> Int64 {
            count(sql)
            return try inner.execute(sql, args: args)
        }

        func exec(_ script: String) throws { try inner.exec(script) }
        func lastInsertRowid() -> Int64 { inner.lastInsertRowid() }
        @discardableResult func transaction<T>(_ block: () throws -> T) throws -> T { try inner.transaction(block) }
        func close() { inner.close() }
    }

    /// The texts a search embedded, in order.
    final class Embedded: @unchecked Sendable {
        private let lock = NSLock()
        private var texts: [String] = []
        func add(_ t: String) { lock.withLock { texts.append(t) } }
        var all: [String] { lock.withLock { texts } }
    }

    static let dims = 384

    final class Files: @unchecked Sendable {
        let tmp: URL
        private let lock = NSLock()
        private var n = 0
        init() throws { tmp = try Fixtures.tempDir("search-speed") }
        func copy(_ name: String) throws -> String {
            let i = lock.withLock { () -> Int in defer { n += 1 }; return n }
            let to = tmp.appendingPathComponent("\(i)-\(name)")
            try FileManager.default.copyItem(at: Fixtures.packs.appendingPathComponent(name), to: to)
            return to.path
        }
    }

    let files: Files
    init() throws { files = try Files() }

    /// The English fixture pack labelled English, with lead vectors (article n along axis n), over `wrap`'s database.
    func englishPack(_ wrap: (any SqlDatabase) -> any SqlDatabase = { $0 }) throws -> WikiPack {
        let path = try files.copy("mini.sqlite")
        let db = try SqliteDatabase(path: path)
        try db.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('language', 'en')")
        try db.exec("CREATE TABLE lead_vecs (article_id INTEGER PRIMARY KEY, scale REAL NOT NULL, vec BLOB NOT NULL)")
        for id in try db.query("SELECT id FROM articles", args: [], map: { $0.long(0) }) {
            try db.execute("INSERT INTO lead_vecs VALUES (?, ?, ?)", args: [.integer(id), .real(1.0 / 127), .blob(Self.axis(id))])
        }
        db.close()
        return try WikiPack.open(db: wrap(try SqliteDatabase(path: path)), zstd: ZstdDecoder())
    }

    static func axis(_ id: Int64) -> Data {
        var d = Data(count: dims)
        d[Int(id % Int64(dims))] = 127
        return d
    }

    func ptPack(_ wrap: (any SqlDatabase) -> any SqlDatabase = { $0 }) throws -> WikiPack {
        try WikiPack.open(db: wrap(try SqliteDatabase(path: files.copy("pt-mini.sqlite"))), zstd: ZstdDecoder())
    }

    func kb(_ wrap: (any SqlDatabase) -> any SqlDatabase = { $0 }) throws -> KnowledgeBase {
        try KnowledgeBase(db: wrap(try SqliteDatabase(path: files.copy("kb.sqlite"))))
    }

    /// The knowledge base's meaning scan (the read of every embedding).
    static let embeddingScan: @Sendable (String) -> Bool = { $0.contains("FROM chunk_embeddings e") }

    /// A lexicon of its own (its English-names index unbuilt), with the golden lexicon's entries.
    static func freshLexicon() -> PtLexicon.Lexicon {
        let l = RagTextGoldenTests.lexicon
        return PtLexicon.Lexicon(entries: zip(l.keys, l.values).map { (key: $0, value: $1) })
    }

    static func hashEmbed(_ t: String) async throws -> [Float] { GoldenEmbedding.hashVec(t) }

    // MARK: Pass 2 reuses pass 1

    @Test func theEnglishNamesPassDoesntEmbedOrScanAgainATextTheFirstPassAlreadyDid() async throws {
        // A Portuguese question whose lexicon name is its own text: the second pass searches the very same text.
        let q = "fotossíntese das plantas"
        #expect(RagPure.searchesInPortuguese(q))
        let lexicon = PtLexicon.Lexicon(entries: [(key: q, value: q)])
        #expect(PtLexicon.englishNamesIn(q, lexicon) == [q])
        let embedded = Embedded()
        var sql: CountingSql?
        let kb = try kb { let c = CountingSql($0, Self.embeddingScan); sql = c; return c }
        _ = try kb.semanticSearch(GoldenEmbedding.hashVec("warm"), limit: 1)
        let scansBefore = try #require(sql).n
        _ = try await Retriever(kb: kb, packs: { [] }, embed: { t in embedded.add(t); return GoldenEmbedding.hashVec(t) }, lexicon: { lexicon })
            .retrieve(q, topK: 6)
        #expect(embedded.all == [q], "one embedding per text a search reads")
        #expect(try #require(sql).n == scansBefore, "the knowledge base isn't read again")
    }

    @Test func aPackSearchAsksThePackForTheStemsOfATextOnce() throws {
        var inserts: CountingSql?
        let pack = try englishPack { let c = CountingSql($0) { $0.hasPrefix("INSERT INTO temp.qtok") }; inserts = c; return c }
        // The English-names pass: its query is its titles, joined, so the pack stems the same text twice.
        let names = ["Black hole", "Vaccine"]
        _ = try pack.search(names.joined(separator: " "), PackSearchOptions(titles: names))
        let first = try #require(inserts).n
        #expect(first > 0, "the search stems something")
        // Every text stemmed once: the same search again stems nothing.
        _ = try pack.search(names.joined(separator: " "), PackSearchOptions(titles: names))
        #expect(try #require(inserts).n == first)
    }

    @Test func aPackScansItsLeadVectorsOncePerVector() throws {
        let pack = try englishPack()
        var vec = [Float](repeating: 0, count: Self.dims)
        vec[Int(try #require(try pack.resolveTitle("Vaccine", fuzzy: false)) % Int64(Self.dims))] = 1
        let opts = PackSearchOptions(queryVec: vec, semanticKeep: 0.8, meaningFloor: 0.5)
        let a = try pack.search("How do jabs train the body", opts)
        let b = try pack.search("How do jabs train the body to fight", opts)
        #expect(pack.meaningScans == 1)
        #expect(a.contains { $0.title == "Vaccine" } && b.contains { $0.title == "Vaccine" })
    }

    // MARK: The knowledge base's embeddings in memory

    @Test func theKnowledgeBaseReadsItsEmbeddingsOnceNotOnEverySearch() throws {
        var sql: CountingSql?
        let kb = try kb { let c = CountingSql($0, Self.embeddingScan); sql = c; return c }
        for q in ["What is a black hole made of", "How do vaccines work", "photosynthesis in plants"] {
            _ = try kb.semanticSearch(GoldenEmbedding.hashVec(q), limit: 12, minSimilarity: 0.0)
        }
        #expect(try #require(sql).n == 1)
    }

    @Test func aPassageAddedOrRemovedIsSearchedAtOnceAndACollectionSwitchedOffIsLeftOut() throws {
        let kb = try kb()
        let vec = GoldenEmbedding.hashVec("zqxv wibblefrob plonk")
        _ = try kb.semanticSearch(vec, limit: 6, minSimilarity: 0.0)
        let loads = kb.vectorLoads
        try kb.createCollection(id: "c1", name: "Mine", sourceFilename: "mine.txt", docCount: 1, chunkCount: 1, sizeBytes: 10)
        try kb.insertChunk(Chunk(chunkId: "c1-d1-c0", docId: "c1-d1", title: "Wibblefrob notes", body: "zqxv wibblefrob plonk", collectionId: "c1"), embedding: vec)
        #expect(try kb.semanticSearch(vec, limit: 6, minSimilarity: 0.0).first?.chunkId == "c1-d1-c0")
        #expect(kb.vectorLoads == loads + 1, "the change reads them again")
        #expect(try kb.semanticSearch(vec, limit: 6, minSimilarity: 0.0, ownOnly: true).map(\.chunkId) == ["c1-d1-c0"])
        try kb.setCollectionActive("c1", false)
        #expect(try !kb.semanticSearch(vec, limit: 6, minSimilarity: 0.0).contains { $0.chunkId == "c1-d1-c0" })
        try kb.setCollectionActive("c1", true)
        #expect(try kb.semanticSearch(vec, limit: 6, minSimilarity: 0.0).first?.chunkId == "c1-d1-c0")
        try kb.deleteCollection("c1")
        #expect(try !kb.semanticSearch(vec, limit: 6, minSimilarity: 0.0).contains { $0.chunkId == "c1-d1-c0" })
    }

    @Test func aChangeWrittenThroughAnotherConnectionIsSearchedToo() throws {
        let path = try files.copy("kb.sqlite")
        let kb = try KnowledgeBase(db: SqliteDatabase(path: path))
        let vec = GoldenEmbedding.hashVec("zqxv wibblefrob plonk")
        _ = try kb.semanticSearch(vec, limit: 6, minSimilarity: 0.0)
        try KnowledgeBase(db: SqliteDatabase(path: path)).insertChunk(Chunk(chunkId: "seed-x", docId: "seed-x", title: "Wibblefrob", body: "zqxv wibblefrob plonk"), embedding: vec)
        #expect(try kb.semanticSearch(vec, limit: 6, minSimilarity: 0.0).first?.chunkId == "seed-x")
    }

    // MARK: Warm-up

    /// Android's "the lexicon isn't hashed whole on each search" (a WeakHashMap keyed by the lexicon map hashed all of it
    /// on each lookup): here the English-names index is held by the lexicon object itself, so the check is that repeated
    /// searches build it once.
    @Test func theLexiconsEnglishNamesIndexIsBuiltOnceForRepeatedSearches() {
        let lexicon = PtLexicon.Lexicon(entries: [(key: "fotossintese", value: "Photosynthesis"), (key: "vacina", value: "Vaccine")])
        for _ in 0..<3 { _ = PtLexicon.englishNamesIn("Como funciona a vacinação e a fotossíntese hoje?", lexicon) }
        #expect(lexicon.titleIndexBuilds == 1)
    }

    @Test func theWarmUpLoadsEverythingOnceAndTheSearchesAfterItLoadNothing() async throws {
        let lexicon = Self.freshLexicon()
        let kb = try kb()
        let enPack = try englishPack()
        let en = OpenPack.format2("local-mini-en", enPack)
        let retriever = Retriever(kb: kb, packs: { [en] }, embed: Self.hashEmbed, lexicon: { lexicon }, floors: .graniteR2)
        let builds = lexicon.titleIndexBuilds
        retriever.warmUp()
        retriever.warmUp()
        #expect(enPack.leadMatrixLoads == 1)
        #expect(kb.vectorLoads == 1)
        #expect(lexicon.titleIndexBuilds == builds + 1)
        _ = try await retriever.retrieve("O que é um buraco negro?", topK: 6)
        _ = try await retriever.retrieve("What is a black hole?", topK: 6)
        #expect(enPack.leadMatrixLoads == 1)
        #expect(kb.vectorLoads == 1)
        #expect(lexicon.titleIndexBuilds == builds + 1)
    }

    @Test func withoutAMeaningFloorTheWarmUpAndTheSearchesLeaveTheLeadVectorsUnread() async throws {
        let kb = try kb()
        let enPack = try englishPack()
        let en = OpenPack.format2("local-mini-en", enPack)
        let lexicon = RagTextGoldenTests.lexicon
        let retriever = Retriever(kb: kb, packs: { [en] }, embed: Self.hashEmbed, lexicon: { lexicon }, floors: .bgeSmall)
        retriever.warmUp()
        #expect(enPack.leadMatrixLoads == 0)
        #expect(kb.vectorLoads == 1)
        _ = try await retriever.retrieve("What is a black hole?", topK: 6)
        #expect(enPack.leadMatrixLoads == 0)
    }

    @Test func aSearchThatArrivesDuringTheWarmUpGetsTheSameResultAndNothingIsLoadedTwice() async throws {
        let q = "O que é um buraco negro e como funciona uma vacina?"
        func retriever(_ kb: KnowledgeBase, _ en: OpenPack, _ lexicon: PtLexicon.Lexicon) -> Retriever {
            Retriever(kb: kb, packs: { [en] }, embed: Self.hashEmbed, lexicon: { lexicon }, floors: .graniteR2)
        }
        let expected = try await retriever(try kb(), .format2("local-mini-en", try englishPack()), Self.freshLexicon()).retrieve(q, topK: 6)
        for _ in 0..<3 {
            let kb = try kb()
            let enPack = try englishPack()
            let lexicon = Self.freshLexicon()
            let r = retriever(kb, .format2("local-mini-en", enPack), lexicon)
            let builds = lexicon.titleIndexBuilds
            let warm = Task.detached { r.warmUp() }
            let found = try await r.retrieve(q, topK: 6)
            await warm.value
            #expect(found == expected)
            #expect(enPack.leadMatrixLoads == 1)
            #expect(kb.vectorLoads == 1)
            #expect(lexicon.titleIndexBuilds == builds + 1)
        }
    }

    // MARK: The other language's pack

    @Test func anotherLanguagesPackIsntSearchedWhenTheQuestionsOwnLanguageFillsThePlacesAndTheResultIsTheSame() async throws {
        let ptQueries = CountingSql(try SqliteDatabase(path: files.copy("pt-mini.sqlite")))
        let pt = OpenPack.format2("local-pt-mini", try WikiPack.open(db: ptQueries, zstd: ZstdDecoder()))
        let en = OpenPack.format2("local-mini-en", try englishPack())
        let kb = try kb()
        let lexicon = RagTextGoldenTests.lexicon
        func search(_ q: String, _ packs: [OpenPack]) async throws -> [Chunk] {
            try await Retriever(kb: kb, packs: { packs }, embed: Self.hashEmbed, lexicon: { lexicon }).retrieve(q, topK: 6)
        }
        for q in ["How does post-quantum cryptography protect a digital signature from quantum computing?", "Which signature schemes resist Shor's algorithm?"] {
            let alone = try await search(q, [en])
            ptQueries.n = 0
            let both = try await search(q, [en, pt])
            #expect(alone.count == 6, "\(alone.map(\.title))")
            #expect(ptQueries.n == 0, "\(q)")
            #expect(alone == both, "\(q)")
        }
    }

    @Test func anotherLanguagesPackIsStillSearchedWhenPlacesAreLeft() async throws {
        var enQueries: CountingSql?
        let en = OpenPack.format2("local-mini-en", try englishPack { let c = CountingSql($0); enQueries = c; return c })
        let pt = OpenPack.format2("local-pt-mini", try ptPack())
        try #require(enQueries).n = 0
        let lexicon = RagTextGoldenTests.lexicon
        let r = try await Retriever(kb: try kb(), packs: { [en, pt] }, embed: Self.hashEmbed, lexicon: { lexicon })
            .retrieve("Fale sobre a Revolução Francesa e o fado em Lisboa", topK: 6)
        #expect(try #require(enQueries).n > 0)
        #expect(r.contains { $0.chunkId.hasPrefix("pack:local-mini-en:") && $0.title == "French Revolution" }, "\(r.map(\.title))")
    }
}
