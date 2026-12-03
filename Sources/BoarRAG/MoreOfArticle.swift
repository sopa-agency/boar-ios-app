import BoarCore
import Foundation

/// S1, "more of the right article" (`SearchArm.s1_1000`; android `MoreOfArticle.kt`, adam 1 Dec): the sources as they are
/// sent today, then whole passages of the top `articles` articles until the sources reach the budget (about 1,000 tokens).
/// Each article's lead goes first, then its passages closest in meaning to the question, one article at a time in turn; a
/// passage that doesn't fit is skipped and a smaller one may still go in.
///
/// One implementation for every answer that reads more: the chat's (`StagedAnswer` and `AnswerPipeline` take `contextFor`)
/// and Deep Research's, per sub-question (`researchFor`). Reads the stores the search already has open: the knowledge base
/// (its parts and their float embeddings) and the format-1 packs (their passages and int8 vectors). `embed` is the search
/// model. Format-2 (FineWiki) articles aren't extended yet, as on Android.
public final class MoreOfArticle: @unchecked Sendable {
    /// One passage of an article, with its place in the article and its similarity to the question.
    public struct Passage: Sendable, Equatable {
        public var chunk: Chunk
        public var order: Int64
        public var sim: Double
        public init(chunk: Chunk, order: Int64, sim: Double) { self.chunk = chunk; self.order = order; self.sim = sim }
    }

    /// The sources, and what S1 did: the articles, how many passages each had and how many it added.
    public struct Filled: Sendable {
        public var result: Compress.Result
        public var articles: [String] = []
        public var articlePassages: [Int] = []
        public var addedPerArticle: [Int] = []
        public var leadsAdded = 0
        public var leadsAlreadyInD = 0
    }

    private let kb: KnowledgeBase
    private let packs: @Sendable () -> [OpenPack]
    private let embed: @Sendable (String) async throws -> [Float]
    private let lock = NSLock()
    private var _last: Filled?

    public init(kb: KnowledgeBase, packs: @escaping @Sendable () -> [OpenPack], embed: @escaping @Sendable (String) async throws -> [Float]) {
        self.kb = kb; self.packs = packs; self.embed = embed
    }

    /// What the last `extend` call did; nil before the first.
    public var last: Filled? { lock.lock(); defer { lock.unlock() }; return _last }
    private func setLast(_ f: Filled?) { lock.lock(); _last = f; lock.unlock() }

    /// Forgets `last`, before a question whose answer may not search (so its row doesn't show the previous one's).
    public func clear() { setLast(nil) }

    /// The chat's context builder (`StagedAnswer`'s and `AnswerPipeline`'s `context`) for `arm`: today's sources
    /// (`Compress.forAnswer`) and then more of the top articles. nil for D, so the answer runs exactly as before.
    public func contextFor(_ arm: String?) -> (@Sendable (String, [Chunk], String) async -> Compress.Result)? {
        guard let budget = SearchArm.budget(arm) else { return nil }
        return { [self] query, found, task in
            await extend(query, found, base: Compress.forAnswer(query, found, taskType: task), budget: budget).result
        }
    }

    /// Deep Research's builder (`DeepResearch`'s `moreSources`) for `arm`: a sub-question's sources as Deep Research keeps
    /// them (compressed to its own budget, off-topic ones dropped), then more of the top articles among those kept, to the
    /// same budget. nil for D.
    public func researchFor(_ arm: String?) -> (@Sendable (String, [Chunk], [Chunk]) async -> [Chunk])? {
        guard let budget = SearchArm.budget(arm) else { return nil }
        return { [self] sub, found, kept in
            let docs = Set(kept.map(\.docId))
            let tokens = kept.reduce(0) { $0 + Compress.approxTokens("\($1.title)\n\($1.body)") }
            let base = Compress.Result(chunks: kept, keptIndices: Array(kept.indices), tokensBefore: tokens, tokensAfter: tokens)
            return await extend(sub, found.filter { docs.contains($0.docId) }, base: base, budget: budget).result.chunks
        }
    }

    /// `base` (the sources as sent today) and more of the top articles of `found` up to `budget` tokens; kept in `last`.
    public func extend(_ query: String, _ found: [Chunk], base: Compress.Result, budget: Int = SearchArm.s1Budget) async -> Filled {
        let articles = Self.topArticles(found)
        let titles = articles.map(\.title)
        if articles.isEmpty || base.tokensAfter >= budget { let f = Filled(result: base, articles: titles); setLast(f); return f }
        // No search model to rank with (it failed): today's sources, never a failed answer.
        guard let q = try? await embed(query) else { let f = Filled(result: base, articles: titles); setLast(f); return f }
        let whole = articles.map { (try? articleOf($0, q)) ?? [] }
        var filled = Self.fill(base, sent: Set(found.map(\.chunkId)), whole: whole, budget: budget)
        filled.articles = titles
        setLast(filled)
        return filled
    }

    /// Every passage of `c`'s article, in article order (the lead first): a format-1 pack's by title, else the knowledge
    /// base's document.
    public func articleOf(_ c: Chunk, _ q: [Float]) throws -> [Passage] {
        if let pack = Self.packOf(c) {
            var db: (any SqlDatabase)?
            for p in packs() { if case .format1(let id, let d) = p, id == pack.id { db = d; break } }
            guard let db else { return [] }
            return try db.query(
                """
                SELECT c.id, c.body, c.source, c.vec FROM chunks_fts f JOIN chunks c ON c.id = f.rowid
                WHERE chunks_fts MATCH ? AND c.title = ? ORDER BY c.id LIMIT \(Self.maxPassages)
                """,
                args: [.text("title:\"\(c.title.replacingOccurrences(of: "\"", with: "\"\""))\""), .text(c.title)]
            ) { r in
                let id = r.long(0)
                let source = r.string(2).flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
                return Passage(
                    chunk: Chunk(chunkId: "pack:\(pack.id):\(id)", docId: c.docId, title: c.title, body: r.string(1)!, source: source, matchType: .semantic),
                    order: id, sim: RagPure.cosineInt8(q, r.blob(3)!)
                )
            }
        }
        return try kb.docPartsWithEmbeddings(c.docId).enumerated().map { n, part in
            Passage(
                chunk: Chunk(chunkId: part.chunkId, docId: c.docId, title: c.title, body: part.body, source: part.source, collectionId: c.collectionId),
                order: Int64(n), sim: part.embedding.map { RagPure.cosine(q, $0) } ?? 0.0
            )
        }
    }

    public static let defaultBudget = SearchArm.s1Budget
    public static let articles = 3
    /// At most this many passages of one pack article are read.
    public static let maxPassages = 400

    /// "pack:<pack id>:<row id>" of a format-1 pack passage, else nil.
    public static func packOf(_ c: Chunk) -> (id: String, row: Int64)? {
        guard c.chunkId.hasPrefix("pack:") else { return nil }
        let rest = String(c.chunkId.dropFirst("pack:".count))
        guard let colon = rest.lastIndex(of: ":"), let row = Int64(rest[rest.index(after: colon)...]) else { return nil }
        return (String(rest[..<colon]), row)
    }

    /// The first passage of each of the first `articles` different documents, in the order the search found them.
    public static func topArticles(_ found: [Chunk]) -> [Chunk] {
        var seen = Set<String>()
        var docs: [String] = []
        for c in found where seen.insert(c.docId).inserted { docs.append(c.docId) }
        return docs.prefix(articles).map { doc in found.first { $0.docId == doc }! }
    }

    /// `base` plus passages of `whole` (each article's passages, in article order) until the sources reach `budget` tokens.
    /// `sent`: the passages the search found (D may send them), never added again.
    public static func fill(_ base: Compress.Result, sent: Set<String>, whole: [[Passage]], budget: Int) -> Filled {
        // Each article's queue: its lead, then the rest by similarity to the question; what D found is already in.
        let leads: [Passage?] = whole.map { all in all.min { $0.order < $1.order } }
        var queues: [[Passage]] = whole.enumerated().map { i, all in
            let rest = all.filter { !sent.contains($0.chunk.chunkId) }
            let lead = leads[i].flatMap { l in rest.contains(l) ? l : nil }
            return (lead.map { [$0] } ?? []) + rest.filter { $0 != lead }.stableSorted { $0.sim > $1.sim }
        }
        func cost(_ p: Passage) -> Int { Compress.approxTokens("\(p.chunk.title)\n\(p.chunk.body)") }
        var used = base.tokensAfter
        var extra: [(Int, Passage)] = []
        // Article by article in turn; a passage that doesn't fit is skipped, a smaller one may still fit.
        while queues.contains(where: { !$0.isEmpty }) {
            for ai in queues.indices {
                if queues[ai].isEmpty { continue }
                let p = queues[ai].removeFirst()
                if used + cost(p) <= budget { extra.append((ai, p)); used += cost(p) }
            }
        }
        // In the prompt: D's sources, then each article's added passages in article order.
        let added = extra.sorted { ($0.0, $0.1.order) < ($1.0, $1.1.order) }.map(\.1.chunk)
        let chunks = base.chunks + added
        return Filled(
            result: Compress.Result(
                chunks: chunks, keptIndices: base.keptIndices, tokensBefore: base.tokensBefore,
                tokensAfter: chunks.reduce(0) { $0 + Compress.approxTokens("\($1.title)\n\($1.body)") }
            ),
            articlePassages: whole.map(\.count),
            addedPerArticle: whole.indices.map { i in extra.filter { $0.0 == i }.count },
            leadsAdded: extra.filter { ai, p in p == leads[ai] }.count,
            leadsAlreadyInD: leads.filter { l in l.map { sent.contains($0.chunk.chunkId) } ?? false }.count
        )
    }
}
