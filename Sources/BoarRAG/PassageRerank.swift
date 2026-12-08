import Foundation

/// V24 (rag-search step 1, Dec 4 2026): the search's passages ranked by each passage's own stored vector. The search takes
/// `pool` passages instead of the answer's few, orders them by the cosine of each one's vector to the question and keeps
/// the best. Measured on the full Portuguese pack (6.5 M passages, all with a vector), every key fact in the prompt went
/// from 8 to 13 of 26 questions, 25 to 32 of 66 with the held-out set, at the same prompt size.
///
/// Only when every installed format-2 pack stores its passages' vectors (chunk_vecs) from the app's own search model:
/// the question is the only text embedded, the rest are primary-key reads. A pack without them would need every passage
/// embedded at question time (about 8 to 10 s on an 8 GB phone), so the search stays as it was (`of` gives nil).
/// The other sources keep the vectors they already store: the knowledge base's float embeddings, a format-1 pack's int8.
/// A passage without one (none stored, or another size) goes after the scored ones, in the search's order.
/// Port of PassageRerank.kt.
public struct PassageRerank: Sendable {
    private let packs: [OpenPack]
    private let kb: KnowledgeBase

    init(packs: [OpenPack], kb: KnowledgeBase) { self.packs = packs; self.kb = kb }

    /// The `topK` passages of `pool` closest to `queryVec` by their stored vectors.
    public func rerank(_ pool: [Chunk], _ queryVec: [Float], _ topK: Int) -> [Chunk] {
        let score = scores(pool, queryVec)
        // A stable sort: equal cosines keep the search's order.
        let scored = pool.filter { score[$0.chunkId] != nil }.stableSorted { score[$0.chunkId]! > score[$1.chunkId]! }
        // At most maxPerArticle passages of one article, across packs (capPerArticle).
        return Self.capPerArticle(scored + pool.filter { score[$0.chunkId] == nil }, topK)
    }

    /// The cosine of each passage's stored vector to the question, for the passages that have one of the question's size.
    public func scores(_ pool: [Chunk], _ queryVec: [Float]) -> [String: Double] {
        var out: [String: Double] = [:]
        var byId: [String: OpenPack] = [:]
        for p in packs { byId[p.id] = p }
        var fromKb: [String] = []
        // Pack passages are "pack:<pack id>:<chunks.id>" (Packs.packHitToChunk, Packs.searchFormat1).
        var perPackOrder: [String] = []
        var perPack: [String: [(String, Int64)]] = [:]
        for c in pool {
            let id = c.chunkId
            var pack: String?
            if id.hasPrefix(Self.prefix) {
                let rest = String(id.dropFirst(Self.prefix.count))
                let packId = rest.lastIndex(of: ":").map { String(rest[..<$0]) } ?? rest
                if byId[packId] != nil { pack = packId }
            }
            let n = Int64(id.lastIndex(of: ":").map { String(id[id.index(after: $0)...]) } ?? id)
            if let pack, let n {
                if perPack[pack] == nil { perPackOrder.append(pack) }
                perPack[pack, default: []].append((id, n))
            } else {
                fromKb.append(id)
            }
        }
        for packId in perPackOrder {
            let ids = perPack[packId]!
            let vecs: [Int64: Data]
            switch byId[packId]! {
            case .format2(_, let pack): vecs = pack.chunkVectors(ids.map(\.1))
            case .format1(_, let db): vecs = (try? Packs.format1Vectors(db, ids.map(\.1))) ?? [:]
            }
            for (chunkId, n) in ids { if let v = vecs[n], v.count == queryVec.count { out[chunkId] = RagPure.cosineInt8(queryVec, v) } }
        }
        if !fromKb.isEmpty {
            let vecs = (try? kb.embeddings(fromKb)) ?? [:]
            for id in fromKb { if let v = vecs[id], v.count == queryVec.count { out[id] = RagPure.cosine(queryVec, v) } }
        }
        return out
    }

    /// Passages the search takes before the rerank keeps the answer's: "V24", 24 for the chat's 4.
    public static let pool = 24
    private static let prefix = "pack:"

    /// Passages of one article (by title) among the sources, across packs: as each pack's own search keeps.
    public static let maxPerArticle = 2

    /// The first `topK` of `ordered` with at most `max` passages of one article (same title, case and spaces
    /// ignored): the same article in several packs filled the sources and pushed out the one with the answer
    /// ("capital de Minas Gerais" with the 11 Portuguese packs, Dec 8). Passages over the cap fill places nothing
    /// else takes. A passage `later` says is in another language goes after every passage in the question's.
    public static func capPerArticle(_ ordered: [Chunk], _ topK: Int, max: Int = maxPerArticle, later: (Chunk) -> Bool = { _ in false }) -> [Chunk] {
        var count: [String: Int] = [:]
        var kept: [Chunk] = [], over: [Chunk] = []
        for c in ordered {
            let key = kotlinTrim(c.title).lowercased()
            let n = count[key] ?? 0
            count[key] = n + 1
            if n < max { kept.append(c) } else { over.append(c) }
        }
        // `later`: another language's passages (PackLanguageOrder) only fill what the question's language leaves, its
        // passages over the cap included (CodeRabbit, PR 167).
        let keptLater = kept.filter(later), keptFirst = kept.filter { !later($0) }
        let overLater = over.filter(later), overFirst = over.filter { !later($0) }
        return Array((keptFirst + overFirst + keptLater + overLater).prefix(Swift.max(0, topK)))
    }

    /// The rerank over these sources, or nil when the search stays as it was: no format-2 pack installed, one without
    /// chunk_vecs, or one whose vectors aren't from the search model named `searchModelSha256`.
    public static func of(_ packs: [OpenPack], _ kb: KnowledgeBase, _ searchModelSha256: String?) -> PassageRerank? {
        let wiki: [WikiPack] = packs.compactMap { if case .format2(_, let p) = $0 { return p } else { return nil } }
        if wiki.isEmpty || !wiki.allSatisfy({ $0.hasChunkVectorsFrom(searchModelSha256) }) { return nil }
        return PassageRerank(packs: packs, kb: kb)
    }
}
