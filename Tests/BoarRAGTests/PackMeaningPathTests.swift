import BoarCore
import BoarRAG
import Foundation
import Testing

/// A format-2 pack with lead vectors and a search model with a meaning floor (granite r2): the articles whose lead is
/// closest to the question are candidates of their own, merged with the keyword shortlist, and keyword hits far from the
/// question are dropped. Without a meaning floor (bge-small) the search is as before (PackMeaningPathTest.kt).
///
/// The fixture's lead vectors are synthetic: article n points along axis n, so a question vector along an axis is close
/// to exactly one article.
@Suite struct PackMeaningPathTests {
    static let dims = 384

    static func packWithLeads(_ name: String, leads: Bool = true) throws -> WikiPack {
        let dir = try Fixtures.tempDir("pack-meaning-\(name)")
        let path = try Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("mini.sqlite"), in: dir)
        let db = try SqliteDatabase(path: path)
        if leads {
            try db.exec("CREATE TABLE lead_vecs (article_id INTEGER PRIMARY KEY, scale REAL NOT NULL, vec BLOB NOT NULL)")
            for id in try db.query("SELECT id FROM articles", args: [], map: { $0.long(0) }) {
                try db.execute("INSERT INTO lead_vecs VALUES (?, ?, ?)", args: [.integer(id), .real(1.0 / 127), .blob(axis(id))])
            }
        }
        return try WikiPack.open(db: db, zstd: ZstdDecoder())
    }

    static func axis(_ id: Int64) -> Data {
        var d = Data(count: dims)
        d[Int(id % Int64(dims))] = 127
        return d
    }

    static func toward(_ pack: WikiPack, _ title: String) throws -> [Float] {
        let id = try #require(try pack.resolveTitle(title, fuzzy: false))
        var v = [Float](repeating: 0, count: dims)
        v[Int(id % Int64(dims))] = 1
        return v
    }

    static func titles(_ hits: [PackHit]) -> [String] { hits.map { "\($0.title) \($0.via)" } }

    @Test func theMeaningPathFindsAnArticleNoKeywordReachesMarkedAsFoundByMeaning() throws {
        let pack = try Self.packWithLeads("alone")
        // No word of this question is in the pack: only its vector can find anything.
        let q = "zqxv wibblefrob plonk"
        let vec = try Self.toward(pack, "Kuala Kubu Bharu")
        #expect(try pack.search(q, PackSearchOptions(queryVec: vec)).isEmpty)
        let hits = try pack.search(q, PackSearchOptions(queryVec: vec, semanticKeep: 0.8, meaningFloor: 0.5))
        #expect(Self.titles(hits) == ["Kuala Kubu Bharu meaning"], "\(Self.titles(hits))")
    }

    @Test func anArticleOverTheMeaningFloorButUnderTheKeepLineStillReachesTheModel() throws {
        let pack = try Self.packWithLeads("between")
        let q = "zqxv wibblefrob plonk"
        let kuala = try Self.toward(pack, "Kuala Kubu Bharu")
        let other = try Self.toward(pack, "Black hole")
        // Cosine 0.8 to Kuala Kubu Bharu: over the floor (0.5), under the keep line (0.9).
        let vec = (0..<kuala.count).map { 0.8 * kuala[$0] + 0.6 * other[$0] }
        let hits = try pack.search(q, PackSearchOptions(queryVec: vec, semanticKeep: 0.9, meaningFloor: 0.5))
        #expect(hits.contains { $0.title == "Kuala Kubu Bharu" && $0.via == "meaning" }, "\(Self.titles(hits))")
    }

    @Test func aKeywordHitFarFromTheQuestionIsDroppedUnderTheMeaningFloor() throws {
        let pack = try Self.packWithLeads("drop")
        let q = "How do jabs train the body to fight a virus"
        let vec = try Self.toward(pack, "Vaccine")
        let before = try pack.search(q, PackSearchOptions(queryVec: vec))
        #expect(before.contains { $0.title == "Quantum computing" }, "\(Self.titles(before))")
        let hits = try pack.search(q, PackSearchOptions(queryVec: vec, semanticKeep: 0.8, meaningFloor: 0.5))
        #expect(hits.contains { $0.title == "Vaccine" }, "\(Self.titles(hits))")
        #expect(!hits.contains { $0.title == "Quantum computing" }, "\(Self.titles(hits))")
    }

    @Test func aWeaklyNamedTitleFarFromTheQuestionIsNotNamedUnderTheMeaningFloor() throws {
        let pack = try Self.packWithLeads("weakname")
        // "French Revolution" holds about a third of this question's weight: named at the small-pack gate, under 0.5.
        let q = WikiPackGateTests.question
        let away = try Self.toward(pack, "Vaccine")
        #expect(try pack.search(q, PackSearchOptions(queryVec: away)).contains { $0.title == "French Revolution" && $0.via == "title" })
        let hits = try pack.search(q, PackSearchOptions(queryVec: away, semanticKeep: 0.8, meaningFloor: 0.5))
        #expect(!hits.contains { $0.title == "French Revolution" && $0.via == "title" }, "\(Self.titles(hits))")
        // Close to the question, it stays named.
        let near = try pack.search(q, PackSearchOptions(queryVec: Self.toward(pack, "French Revolution"), semanticKeep: 0.8, meaningFloor: 0.5))
        #expect(Self.titles(near).first == "French Revolution title")
    }

    @Test func withoutLeadVectorsAMeaningFloorChangesNothing() throws {
        let pack = try Self.packWithLeads("noleads", leads: false)
        let q = "How do jabs train the body to fight a virus"
        var vec = [Float](repeating: 0, count: Self.dims)
        vec[0] = 1
        #expect(
            Self.titles(try pack.search(q, PackSearchOptions(queryVec: vec)))
                == Self.titles(try pack.search(q, PackSearchOptions(queryVec: vec, semanticKeep: 0.8, meaningFloor: 0.5)))
        )
    }

    @Test func theNearestLeadsComeClosestFirstAndStopAtTheFloor() throws {
        let pack = try Self.packWithLeads("nearest")
        let v = try Self.toward(pack, "Vaccine")
        let other = try Self.toward(pack, "Black hole")
        let q = (0..<Self.dims).map { 0.8 * v[$0] + 0.6 * other[$0] }
        let near = try pack.nearestLeads(q, floor: 0.5, pool: 10).map { try pack.article($0.0).title }
        #expect(near == ["Vaccine", "Black hole"])
        #expect(try pack.nearestLeads(q, floor: 0.7, pool: 10).map { try pack.article($0.0).title } == ["Vaccine"])
    }
}
