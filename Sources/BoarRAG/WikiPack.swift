import BoarCore
import Foundation

/// Search over a large knowledge pack (format 2, built by scripts/build-wiki-pack.mjs): Wikipedia, Wikivoyage and
/// other sources' text in zstd blocks, a contentless FTS5 index, redirects and per-article popularity. Port of
/// src/rag/wikiPack.ts; outputs match it (golden tests).
///
/// The retrieval design is derived from AndroidLM's Corpus.kt / rag.py (https://github.com/Phineas1500/AndroidLM,
/// Apache-2.0; see android-native/NOTICE): rarest-first query stems with a df cut, whole-index BM25 with a title-column
/// weight and a popularity prior, titles resolved through redirects, and per-article passages (lead + best sections).
/// BOAR's additions: title candidates taken from the question itself, action/explain/travel handling, lay sources.
///
/// Calls are synchronous (SQLite) and serialized per pack; run them off the main actor.
public final class WikiPack: @unchecked Sendable {
    private let db: any SqlDatabase
    private let zstd: any Zstd
    public let meta: [String: String]
    private let nIndexed: Double
    private let hasRedirects: Bool
    private let hasDf: Bool
    private let hasMeta: Bool
    /// Sources besides Wikipedia and Wikivoyage in a multi-source pack: their titles count as names too.
    private let topicSources: [PackSource]
    /// The pack's Wikipedia: pt.wikipedia for a Portuguese pack (meta.language "pt"), else en.wikipedia.
    public let wikiSource: PackSource
    /// Articles in the pack: the named-title gate scales with it.
    public let articleCount: Int64
    private let hasLeadVecs: Bool
    /// The pack stores a vector for every passage (chunk_vecs, the builder's --chunk-vecs).
    private let hasChunkVecs: Bool

    private let lock = NSRecursiveLock()
    private var _tuning = PackTuning()
    private var blocks = FifoCache<Int64, Data>(max: 16)
    private var articles = FifoCache<Int64, PackArticle>(max: 16)
    private var resolved = FifoCache<String, ResolvedId>(max: 512)

    private struct ResolvedId { var id: Int64? }

    public struct Result: Sendable, Equatable {
        public var hits: [PackHit]
        public var stems: [Stem]
    }

    public struct Named: Sendable, Equatable {
        public var id: Int64
        public var share: Double
    }

    public struct PackError: Error, CustomStringConvertible {
        public var description: String
    }

    private init(
        db: any SqlDatabase, zstd: any Zstd, meta: [String: String], nIndexed: Double, hasRedirects: Bool, hasDf: Bool, hasMeta: Bool,
        topicSources: [PackSource], wikiSource: PackSource, articleCount: Int64, hasLeadVecs: Bool, hasChunkVecs: Bool
    ) {
        self.db = db; self.zstd = zstd; self.meta = meta; self.nIndexed = nIndexed
        self.hasRedirects = hasRedirects; self.hasDf = hasDf; self.hasMeta = hasMeta; self.topicSources = topicSources
        self.wikiSource = wikiSource; self.articleCount = articleCount; self.hasLeadVecs = hasLeadVecs
        self.hasChunkVecs = hasChunkVecs
    }

    public var tuning: PackTuning {
        get { lock.withLock { _tuning } }
        set { lock.withLock { _tuning = newValue } }
    }

    private static let words = Rx("[\\p{L}\\p{N}]+")

    /// [stem, idf] for the content words of `text`, stemmed by FTS5 itself. Remembered per text: a search asks for the same
    /// words' stems again and again (the question, each title candidate twice, the English-names pass's query and its
    /// titles, which are the same text), and each ask is a few statements on the pack. The pack is read-only.
    public func stems(_ text: String) throws -> [Stem] {
        try lock.withLock {
            if let s = stemsMemo[text] { return s }
            let s = try stemsOf(text)
            stemsMemo[text] = s
            return s
        }
    }

    private var stemsMemo = FifoCache<String, [Stem]>(max: 256)

    private func stemsOf(_ text: String) throws -> [Stem] {
        try termDocs(text).compactMap { term, doc in
            if let doc, doc > 0 { return Stem(stem: term, idf: log(nIndexed / Double(doc))) }
            return nil
        }
    }

    private var termsMemo = FifoCache<String, [TermDoc]>(max: 256)

    private struct TermDoc { var term: String; var doc: Int64? }

    /// FTS5's terms for the content words of `text`, each with its passage count (nil: none). Remembered per text.
    private func termDocs(_ text: String) throws -> [(String, Int64?)] {
        try lock.withLock {
            if let t = termsMemo[text] { return t.map { ($0.term, $0.doc) } }
            let ws = Self.words.all(text.lowercased()).map(\.value).filter { $0.u16Count > 1 && !WikiPackText.stopwords.contains($0) }
            if ws.isEmpty { return [] }
            try db.execute("DELETE FROM temp.qtok")
            try db.execute("INSERT INTO temp.qtok (x) VALUES (?)", args: [.text(ws.joined(separator: " "))])
            let terms = try db.query("SELECT term FROM temp.qtok_v") { $0.string(0)! }
            let out = try terms.map { TermDoc(term: $0, doc: try docCount($0)) }
            termsMemo[text] = out
            return out.map { ($0.term, $0.doc) }
        }
    }

    /// Passages holding FTS5 `term` (the df table for frequent terms, else the index), or nil: none.
    private func docCount(_ term: String) throws -> Int64? {
        var doc: Int64? = nil
        if hasDf { doc = try db.query("SELECT doc FROM df WHERE term = ?", args: [.text(term)]) { $0.long(0) }.first }
        if doc == nil { doc = try db.query("SELECT doc FROM temp.fts_v WHERE term = ?", args: [.text(term)]) { $0.long(0) }.first }
        return doc
    }

    private static let wordOnly = Rx("^[\\p{L}\\p{N}]+\\z")

    /// The words of `text` no passage of this pack has (FTS5's own terms, so stemmed and without accents; numbers alone
    /// aside): "Glamsterveld", "pluronium". NothingRelevant's signal.
    public func unknownTerms(_ text: String) throws -> [String] {
        try termDocs(text).filter { term, doc in (doc == nil || doc! <= 0) && !term.unicodeScalars.allSatisfy { $0.properties.generalCategory == .decimalNumber } }.map(\.0)
    }

    /// Some passage of this pack has one of `words` (FTS5's terms for them, so stemmed and without accents): RealWords'
    /// check that "cozinhei" is a form of "cozinhar". Not remembered, one tokenizing statement for all, stops at the first.
    public func hasAnyWord(_ words: [String]) throws -> Bool {
        let ws = words.map { $0.lowercased() }.filter { !$0.isEmpty && Self.wordOnly.contains($0) }
        if ws.isEmpty { return false }
        return try lock.withLock {
            try db.execute("DELETE FROM temp.qtok")
            try db.execute("INSERT INTO temp.qtok (x) VALUES (?)", args: [.text(ws.joined(separator: " "))])
            let terms = try db.query("SELECT term FROM temp.qtok_v") { $0.string(0)! }
            for t in terms where (try docCount(t) ?? 0) > 0 { return true }
            return false
        }
    }

    /// FTS5's terms for one `word` (none for an empty or non-word one), not remembered: NothingRelevant maps its unknown
    /// terms back to the question's words.
    public func termsOf(_ word: String) throws -> [String] {
        let w = word.lowercased()
        if w.isEmpty || !Self.wordOnly.contains(w) { return [] }
        return try lock.withLock {
            try db.execute("DELETE FROM temp.qtok")
            try db.execute("INSERT INTO temp.qtok (x) VALUES (?)", args: [.text(w)])
            return try db.query("SELECT term FROM temp.qtok_v") { $0.string(0)! }
        }
    }

    /// Rarest-first stems, dropping those in more than `maxDf` of chunks while `keepMin` rarer ones remain.
    public func queryTerms(_ stems: [Stem], maxDf: Double = 0.02, keepMin: Int = 3) -> [String] {
        let ranked = stems.stableSorted { $0.idf > $1.idf }
        let kept = ranked.filter { $0.idf >= log(1 / maxDf) }.map(\.stem)
        return kept.count >= keepMin ? kept : ranked.prefix(keepMin).map(\.stem)
    }

    private func block(_ id: Int64) throws -> Data {
        if let b = blocks[id] { return b }
        guard let z = try db.query("SELECT zdata FROM blocks WHERE id = ?", args: [.integer(id)], map: { $0.blob(0)! }).first else {
            throw PackError(description: "pack block \(id) missing")
        }
        let d = try zstd.decompress(z)
        blocks[id] = d
        return d
    }

    /// article_meta has an attribution column (authors to credit, e.g. Stack Exchange Q&A packs; licence audit, Dec 5).
    private lazy var hasAttribution: Bool = {
        hasMeta && ((try? db.query("SELECT name FROM pragma_table_info('article_meta')", args: [], map: { $0.string(0) })) ?? []).contains("attribution")
    }()

    public func article(_ id: Int64) throws -> PackArticle {
        try lock.withLock {
            if let a = articles[id] { return a }
            struct Row { var title: String; var source: Int; var views: Int64; var blockId: Int64; var off: Int; var len: Int }
            guard let a = try db.query(
                "SELECT title, source, views, block_id, off, len FROM articles WHERE id = ?", args: [.integer(id)],
                map: { Row(title: $0.string(0)!, source: $0.int(1), views: $0.long(2), blockId: $0.long(3), off: $0.int(4), len: $0.int(5)) }
            ).first else { throw PackError(description: "pack article \(id) missing") }
            let blockData = try block(a.blockId)
            guard a.off >= 0, a.len >= 0, a.off + a.len <= blockData.count else { throw PackError(description: "pack article \(id) is outside its block") }
            let text = String(decoding: blockData.subdata(in: (blockData.startIndex + a.off)..<(blockData.startIndex + a.off + a.len)), as: UTF8.self)
            var url: String? = nil, license: String? = nil, attribution: String? = nil
            if hasMeta, let m = try db.query(
                "SELECT url, license\(hasAttribution ? ", attribution" : "") FROM article_meta WHERE article_id = ?", args: [.integer(id)],
                map: { (url: $0.string(0), license: $0.string(1), attribution: hasAttribution ? $0.string(2) : nil) }
            ).first {
                url = (m.url?.isEmpty ?? true) ? nil : m.url
                license = (m.license?.isEmpty ?? true) ? nil : m.license
                let trimmed = m.attribution?.trimmingCharacters(in: .whitespacesAndNewlines)
                attribution = (trimmed?.isEmpty ?? true) ? nil : trimmed
            }
            let art = PackArticle(
                id: id, title: a.title, source: Self.sources.indices.contains(a.source) ? Self.sources[a.source] : .enwiki, views: a.views,
                text: text, url: url, license: license, attribution: attribution
            )
            articles[id] = art
            return art
        }
    }

    /// Article id for a title: exact (case-insensitive), then redirects, then (fuzzy) a title search.
    public func resolveTitle(_ title: String, fuzzy: Bool = true, source: PackSource? = nil) throws -> Int64? {
        let source = source ?? wikiSource
        return try lock.withLock {
            let key = "\(fuzzy ? "f" : "x"):\(source.key):\(title)"
            if let r = resolved[key] { return r.id }
            let src = Int64(Self.sources.firstIndex(of: source) ?? -1)
            var id = try db.query(
                "SELECT id FROM articles WHERE title = ? COLLATE NOCASE AND source = ? ORDER BY views DESC LIMIT 1",
                args: [.text(title), .integer(src)], map: { $0.long(0) }
            ).first
            if id == nil && hasRedirects {
                id = try db.query(
                    "SELECT r.article_id FROM redirects r JOIN articles a ON a.id = r.article_id WHERE r.title = ? AND a.source = ? ORDER BY a.views DESC LIMIT 1",
                    args: [.text(title), .integer(src)], map: { $0.long(0) }
                ).first
            }
            let ws = Self.words.all(title.lowercased()).map(\.value)
            if id == nil && fuzzy && ws.count >= 2 {
                let match = "title:(\(ws.map { "\"\($0)\"" }.joined(separator: " AND ")))"
                let rows = try db.query(
                    """
                    SELECT a.id, a.title, a.views FROM (SELECT rowid FROM fts WHERE fts MATCH ? ORDER BY bm25(fts, 8.0, 0.0, 0.0) LIMIT 30) f
                    JOIN chunks c ON c.id = f.rowid JOIN articles a ON a.id = c.article_id WHERE a.source = ?
                    """,
                    args: [.text(match), .integer(src)], map: { ($0.long(0), $0.string(1)!, $0.long(2)) }
                )
                var best = -Double.infinity
                for (rid, rtitle, views) in rows {
                    let extra = max(0, Self.words.all(rtitle).count - ws.count)
                    if extra > 1 { continue }
                    let k = log10(10.0 + Double(views)) - 0.5 * Double(extra)
                    if k > best { best = k; id = rid }
                }
            }
            resolved[key] = ResolvedId(id: id)
            return id
        }
    }

    /// BM25-like score of a passage, 0..1; question terms in the heading count double.
    private func passageScore(_ text: String, _ start: Int, _ end: Int, _ stems: [Stem]) -> Double {
        let body = text.u16Sub(start, end).lowercased()
        let heading = WikiPackText.sectionAt(text, start).lowercased()
        var total = stems.reduce(0.0) { $0 + $1.idf }
        if total == 0.0 { total = 1.0 }
        var score = 0.0
        for s in stems {
            let p = WikiPackText.prefixOf(s.stem)
            let tf = Double(WikiPackText.countAtBoundary(p, body) + 2 * WikiPackText.countAtBoundary(p, heading))
            score += (s.idf * tf) / (tf + 1.5)
        }
        return score / total
    }

    private func hit(_ articleId: Int64, _ chunkId: Int64, _ start: Int, _ end: Int, _ score: Double, _ via: String, lead: Bool = false) throws -> PackHit {
        let a = try article(articleId)
        let section = WikiPackText.sectionAt(a.text, start)
        let slice = a.text.u16Sub(start, end)
        return PackHit(
            articleId: articleId, chunkId: chunkId, title: a.title, section: section, text: Js.trim(slice), start: start, end: end,
            score: WikiPackText.jsRound2(score), via: via, source: a.source, views: a.views, lead: lead,
            action: !lead && WikiPackText.isActionPassage(section, slice), url: a.url, license: a.license, attribution: a.attribution
        )
    }

    private struct Scored: Equatable { var id: Int64; var start: Int; var end: Int; var s: Double; var sec: String }

    /// The article's lead chunk plus its `nSections` chunks that best cover the question.
    public func articlePassages(_ articleId: Int64, _ stems: [Stem], nSections: Int = 2, action: Bool = false, explain: Bool = false) throws -> [PackHit] {
        try lock.withLock {
            let a = try article(articleId)
            struct Row { var id: Int64; var start: Int; var end: Int }
            let rows = try db.query("SELECT id, start, end FROM chunks WHERE article_id = ? ORDER BY id", args: [.integer(articleId)]) {
                Row(id: $0.long(0), start: $0.int(1), end: $0.int(2))
            }
            if rows.isEmpty { return [] }
            let leadIndex = (a.text.u16StartsWith("Key facts:", at: rows[0].start) && rows.count > 1) ? 1 : 0
            let lead = rows[leadIndex]
            var seenSec = Set<String>()
            let scoredAll: [Scored] = rows.enumerated().filter { $0.offset != leadIndex }.map { (_, r) in
                let sec = WikiPackText.sectionAt(a.text, r.start)
                let s = passageScore(a.text, r.start, r.end, stems)
                if !action { return Scored(id: r.id, start: r.start, end: r.end, s: s, sec: sec) }
                let kind = WikiPackText.sectionKind(sec)
                if kind == "background" { return Scored(id: r.id, start: r.start, end: r.end, s: s * 0.3, sec: sec) }
                let share = WikiPackText.instructionShare(a.text.u16Sub(r.start, r.end))
                if kind == "other" { return Scored(id: r.id, start: r.start, end: r.end, s: share >= 0.35 ? s + 0.5 + 0.4 * share : s, sec: sec) }
                return Scored(id: r.id, start: r.start, end: r.end, s: s + (kind == "action" ? 0.5 : 0.25) + 0.4 * share, sec: sec)
            }
            let scored = scoredAll.stableSorted { $0.s != $1.s ? $0.s > $1.s : $0.start > $1.start }.filter { seenSec.insert($0.sec).inserted }
            let ordered = action ? WikiPackText.stepsFirst(scored, score: { $0.s }, sectionOf: { $0.sec }) : scored
            let picked = ordered.prefix(max(0, nSections)).filter { $0.s > 0.15 }
            func leadHit() throws -> PackHit { try hit(articleId, lead.id, lead.start, lead.end, 1.0, "title", lead: true) }
            if explain {
                let titleLow = a.title.lowercased()
                let beyond = stems.filter { WikiPackText.countAtBoundary(WikiPackText.prefixOf($0.stem), titleLow, firstOnly: true) == 0 }
                func cover(_ start: Int, _ end: Int) -> Int {
                    let low = a.text.u16Sub(start, end).lowercased()
                    return beyond.filter { WikiPackText.countAtBoundary(WikiPackText.prefixOf($0.stem), low, firstOnly: true) > 0 }.count
                }
                if let best = picked.stableSorted(by: { cover($0.start, $0.end) > cover($1.start, $1.end) }).first,
                   cover(best.start, best.end) > cover(lead.start, lead.end) {
                    var out = [try hit(articleId, best.id, best.start, best.end, best.s, "title"), try leadHit()]
                    for p in picked where p != best { out.append(try hit(articleId, p.id, p.start, p.end, p.s, "title")) }
                    return out
                }
            }
            var out = [try leadHit()]
            for p in picked { out.append(try hit(articleId, p.id, p.start, p.end, p.s, "title")) }
            return out
        }
    }

    /// bm25()'s ranking without reading article text; at most `perArticle` per article.
    public func bm25Candidates(_ stems: [Stem], pool: Int? = nil, prior: Double? = nil, perArticle: Int = 2) throws -> [Candidate] {
        try lock.withLock {
            let tuning = _tuning
            let pool = pool ?? tuning.pool, prior = prior ?? tuning.prior
            let terms = queryTerms(stems)
            if terms.isEmpty { return [] }
            let w = tuning.weights.map(Self.jsNumber).joined(separator: ", ")
            let rows = try db.query(
                """
                SELECT f.rowid AS id, f.s, c.article_id, c.start, c.end, a.views
                FROM (SELECT rowid, bm25(fts, \(w)) AS s FROM fts WHERE fts MATCH ? ORDER BY s LIMIT ?) f
                JOIN chunks c ON c.id = f.rowid JOIN articles a ON a.id = c.article_id
                """,
                args: [.text(terms.map(WikiPackText.matchTerm).joined(separator: " OR ")), .integer(Int64(pool))]
            ) {
                Candidate(chunkId: $0.long(0), articleId: $0.long(2), start: $0.int(3), end: $0.int(4), score: -$0.double(1) + prior * log10(1.0 + Double($0.long(5))))
            }
            let sorted = rows.stableSorted { a, b in
                if a.score != b.score { return a.score > b.score }
                if a.articleId != b.articleId { return a.articleId > b.articleId }
                return a.start > b.start
            }
            var per: [Int64: Int] = [:]
            return sorted.filter { c in
                let n = per[c.articleId] ?? 0
                per[c.articleId] = n + 1
                return n < perArticle
            }
        }
    }

    public func bm25(_ stems: [Stem]) throws -> [PackHit] { try bm25Candidates(stems).map(materialize) }

    private func materialize(_ c: Candidate) throws -> PackHit { try hit(c.articleId, c.chunkId, c.start, c.end, c.score, "bm25") }

    private static let disambig = Rx("(?i)\\(disambiguation\\)\\z")
    private static let upperStart = Rx("^\\p{Lu}")
    private static let regionBefore = Rx("\\p{Lu}[\\p{L}\\p{N}.'\u{2019}-]*,\(Js.ws)*\\z")
    private static let regionAfter = Rx("^,\(Js.ws)*(\\p{Lu}[\\p{L}.'\u{2019}-]*(?:\(Js.ws)+\\p{Lu}[\\p{L}.'\u{2019}-]*){0,3})")
    private static let wsRun = Rx("\(Js.ws)+")

    private func isDisambiguationPage(_ id: Int64) throws -> Bool {
        guard let t = try db.query("SELECT title FROM articles WHERE id = ?", args: [.integer(id)], map: { $0.string(0) }).first, let title = t else { return false }
        return Self.disambig.contains(title)
    }

    private func isRare(_ word: String, _ rare: Set<String>) throws -> Bool {
        try stems(word).first.map { rare.contains($0.stem) } ?? false
    }

    /// Articles the question names (its longest n-grams that are titles or redirects), with their share of its weight.
    public func titlesInQuestion(_ query: String, _ stems: [Stem], max maxNames: Int = 4) throws -> [Named] {
        try lock.withLock {
            let rare = Set(stems.filter { $0.idf >= log(1 / 0.002) }.map(\.stem))
            let content = stems.filter { !WikiPackText.foreignFunctionWords.contains($0.stem) && !WikiPackText.actionWords.contains($0.stem) }
            var weight: [String: Double] = [:]
            for s in content { weight[s.stem] = s.idf }
            var total = content.reduce(0.0) { $0 + $1.idf }
            if total == 0.0 { total = 1.0 }
            let sources: [PackSource] = (WikiPackText.travelIntent.contains(query) ? [.enwikivoyage, wikiSource] : [wikiSource, .enwikivoyage]) + topicSources
            var found: [Named] = []
            var used: [String] = []
            let travel = WikiPackText.isTravelQuestion(query)
            let opening = (Self.words.find(query)?.value ?? "").lowercased()
            var unresolvedNames: [[String]] = []
            let destination = travel ? try destinationOf(query, opening) : nil
            for cand in WikiPackText.titleCandidates(query) {
                if used.count >= maxNames { break }
                let lower = cand.lowercased()
                if used.contains(where: { $0.contains(lower) }) { continue }
                let single = !cand.contains(" ")
                if single && lower == opening && WikiPackText.questionWords.contains(lower) { continue }
                if single && !Self.upperStart.contains(cand) {
                    let notRare = !(try isRare(lower, rare))
                    if notRare, !(try self.stems(lower)).isEmpty { continue }
                }
                if single && unresolvedNames.contains(where: { $0.contains(lower) }) { continue }
                var ids: [(Int64, Bool)] = []
                for source in sources {
                    let sing = WikiPackText.singularTitle(cand)
                    var id = try resolveTitle(cand, fuzzy: false, source: source)
                    if id == nil, let sing { id = try resolveTitle(sing, fuzzy: false, source: source) }
                    if let id, try isDisambiguationPage(id) { continue }
                    if let id, !found.contains(where: { $0.id == id }) { ids.append((id, topicSources.contains(source))) }
                }
                if ids.isEmpty {
                    let ws = Self.wsRun.split(lower)
                    if ws.count > 1 && Self.wsRun.split(cand).allSatisfy({ Self.upperStart.contains($0) }) { unresolvedNames.append(ws) }
                    continue
                }
                let own = try self.stems(cand)
                let wordSet = Set(Self.words.all(lower).map(\.value).filter { $0.u16Count > 1 && !WikiPackText.stopwords.contains($0) })
                let share = own.count < wordSet.count ? 1.0 : own.reduce(0.0) { $0 + (weight[$1.stem] ?? 0.0) } / total
                for (id, primary) in ids { found.append(Named(id: id, share: primary ? 1.0 : share)) }
                used.append(lower)
            }
            if let destination {
                if let at = found.firstIndex(where: { $0.id == destination }) { found.remove(at: at) }
                found.insert(Named(id: destination, share: 1.0), at: 0)
            }
            return found
        }
    }

    /// The destination of a travel question: the first place, after a place cue, that is a Wikivoyage guide.
    private func destinationOf(_ query: String, _ opening: String) throws -> Int64? {
        func at(_ c: String) -> Int {
            let rx = Rx("(^|[^\\p{L}\\p{N}])\(NSRegularExpression.escapedPattern(for: c))(?![\\p{L}\\p{N}])")
            guard let m = rx.find(query) else { return -1 }
            return m.start + (m.group(1) ?? "").u16Count
        }
        struct Cand { var text: String; var pos: Int }
        let placed: [Cand] = WikiPackText.titleCandidates(query).filter { Self.upperStart.contains($0) }
            .map { Cand(text: $0, pos: at($0)) }.filter { $0.pos >= 0 }
        let cands: [Cand] = placed.stableSorted { (a: Cand, b: Cand) -> Bool in
            if a.pos != b.pos { return a.pos < b.pos }
            return a.text.u16Count > b.text.u16Count
        }
        var unresolved: [(Int, Int)] = []
        for cand in cands {
            let c = cand.text, pos = cand.pos
            let end = pos + c.u16Count
            if unresolved.contains(where: { pos >= $0.0 && end <= $0.1 }) { continue }
            let single = !c.contains(" ")
            let lower = c.lowercased()
            if single && lower == opening && WikiPackText.questionWords.contains(lower) { continue }
            let before = query.u16Sub(0, pos)
            if WikiPackText.originCue.contains(before) || !WikiPackText.placeCue.contains(before) { continue }
            if Self.regionBefore.contains(before) { continue }
            let region = Self.regionAfter.find(query.u16Sub(from: end))?.group(1)
            var id: Int64? = nil
            if let region { id = try resolveTitle("\(c) (\(region))", fuzzy: false, source: .enwikivoyage) }
            if id == nil { id = try resolveTitle(c, fuzzy: false, source: .enwikivoyage) }
            guard let found = id else {
                if !single && Self.wsRun.split(c).allSatisfy({ Self.upperStart.contains($0) }) { unresolved.append((pos, end)) }
                continue
            }
            if try isDisambiguationPage(found) { continue }
            return found
        }
        return nil
    }

    public func search(_ query: String, _ opts: PackSearchOptions = PackSearchOptions()) throws -> [PackHit] { try searchDetailed(query, opts).hits }

    /// Named articles first (lead + best sections, round-robin), then BM25 hits covering at least half the topic.
    public func searchDetailed(_ query: String, _ opts: PackSearchOptions = PackSearchOptions()) throws -> Result {
        try lock.withLock {
            let stems = try self.stems(query)
            let tuning = _tuning
            let gate = tuning.namedMinShare ?? WikiPackText.namedMinShare(articles: articleCount)
            var named = try titlesInQuestion(query, stems).filter { $0.share >= gate }
            // A title named with less than the full-size gate's share must also be close to the question by meaning, when
            // the search model has a meaning floor: "ETH" names ETH Zurich in a question about staking ETH.
            if let nameFloor = opts.meaningFloor, let queryVec = opts.queryVec, hasLeadVecs {
                let weak = named.filter { $0.share < WikiPackText.namedMinShareFull }.map(\.id)
                if !weak.isEmpty {
                    let sim = try leadSimilarity(weak, queryVec)
                    named = named.filter { n in n.share >= WikiPackText.namedMinShareFull || (sim[n.id] ?? 1.0) >= nameFloor }
                }
            }
            var ids = named.map(\.id)
            for t in opts.titles {
                if let id = try resolveTitle(t), !ids.contains(id) { ids.append(id) }
            }
            let action = opts.action ?? WikiPackText.hasActionIntent(query)
            var lay = 0
            var hits = try titleHits(ids, stems, 5, action, opts.explain ?? Explain.hasExplainIntent(query))
            let limit = max(opts.k, ids.count * 2)
            let topic = opts.titles.isEmpty ? stems : try self.stems(opts.titles.joined(separator: " "))
            let topicOrStems = topic.isEmpty ? stems : topic
            var seen = Set(hits.map(\.chunkId))
            var keyword: [Candidate]? = nil
            if hits.count < limit {
                var kw = try bm25Candidates(stems)
                let floor = opts.meaningFloor
                // The meaning path: the articles whose lead is closest to the question, merged with the keyword shortlist.
                var meaning: [(Int64, Double)] = []
                if let floor, let queryVec = opts.queryVec, hasLeadVecs { meaning = nearestLeads(queryVec, floor: floor, pool: Self.meaningPool) }
                let sem: [Int64: Double]? = try opts.queryVec.map { v in
                    var m = try leadSimilarity(kw.map(\.articleId), v)
                    for (id, s) in meaning { m[id] = s }
                    return m
                }
                var meaningOnly = Set<Int64>()
                let meaningIds = Set(meaning.map(\.0))
                if !meaning.isEmpty { kw = try mergeByRank(kw, meaning, &meaningOnly) }
                let w = tuning.semanticWeight
                if let sem, !sem.isEmpty, w > 0, !kw.isEmpty {
                    let known = sem.values.sorted()
                    let median = known[known.count / 2]
                    let maxScore = Swift.max(kw.map(\.score).max()!, 1e-9)
                    func blended(_ c: Candidate) -> Double { (1 - w) * (c.score / maxScore) + w * (sem[c.articleId] ?? median) }
                    kw = kw.stableSorted { blended($0) > blended($1) }
                }
                keyword = kw
                for c in kw {
                    if hits.count >= limit { break }
                    if seen.contains(c.chunkId) { continue }
                    var h = try materialize(c)
                    if meaningOnly.contains(c.chunkId) { h.via = "meaning" }
                    let s = sem?[c.articleId]
                    let covered = WikiPackText.coverage("\(h.title) \(h.text)", topicOrStems) >= 0.5
                    // With a meaning floor: an article the meaning path found (at or over the floor) is relevant; a keyword hit
                    // whose article is far from the question is dropped even when its words match ("Quadratic function" for
                    // quadratic funding); an article without a lead vector keeps the old test.
                    let relevant: Bool
                    if let floor, let s {
                        relevant = meaningIds.contains(c.articleId) || s >= opts.semanticKeep || (covered && s >= floor)
                    } else {
                        relevant = covered || (s ?? 0.0) >= opts.semanticKeep
                    }
                    let perArticle = hits.filter { $0.articleId == c.articleId }.count
                    if action && perArticle >= 3 { continue }
                    if relevant && !hits.contains(where: { WikiPackText.nearDuplicate($0.text, h.text) }) {
                        if action {
                            let acts = try articlePassages(c.articleId, stems, nSections: 3, action: true).filter { $0.action && !seen.contains($0.chunkId) }
                            if !acts.isEmpty && acts[0].chunkId != h.chunkId {
                                for act in acts.prefix(max(0, 3 - perArticle)) {
                                    var a = act
                                    a.via = "bm25"; a.score = h.score
                                    hits.append(a)
                                    seen.insert(act.chunkId)
                                }
                                continue
                            }
                        }
                        hits.append(h)
                        seen.insert(c.chunkId)
                    }
                }
            }
            if action {
                let pool = try keyword ?? bm25Candidates(stems)
                if !hits.contains(where: { $0.source == .usgov }) {
                    for c in pool {
                        if seen.contains(c.chunkId) { continue }
                        let h = try materialize(c)
                        if h.source != .usgov || WikiPackText.coverage("\(h.title) \(h.text)", topicOrStems) < 0.5 { continue }
                        let acts = Array(try articlePassages(c.articleId, stems, nSections: 3, action: true).filter { $0.action && !seen.contains($0.chunkId) }.prefix(2))
                        if acts.isEmpty { continue }
                        hits.insert(contentsOf: acts.map { var a = $0; a.via = "bm25"; return a }, at: min(1, hits.count))
                        for a in acts { seen.insert(a.chunkId) }
                        lay += acts.count
                        break
                    }
                }
                if !hits.contains(where: { WikiPackText.laySources.contains($0.source) }) {
                    for c in pool {
                        if lay >= 2 { break }
                        if seen.contains(c.chunkId) { continue }
                        let h = try materialize(c)
                        if !WikiPackText.laySources.contains(h.source) || WikiPackText.coverage("\(h.title) \(h.text)", topicOrStems) < 0.5 { continue }
                        if hits.contains(where: { WikiPackText.nearDuplicate($0.text, h.text) }) { continue }
                        hits.append(h)
                        seen.insert(c.chunkId)
                        lay += 1
                    }
                }
            }
            var result = hits
            if hits.count < opts.minHits, let expand = opts.expand {
                let extra = expand(query).filter { !Js.trim($0).isEmpty }
                if !extra.isEmpty {
                    let more = try search("\(query) \(extra.joined(separator: " "))", PackSearchOptions(titles: opts.titles + extra, k: opts.k))
                    let have = Set(hits.map(\.chunkId))
                    result = hits + more.filter { !have.contains($0.chunkId) }
                }
            }
            return Result(hits: Array(result.prefix(max(0, limit + lay))), stems: stems)
        }
    }

    private func titleHits(_ ids: [Int64], _ stems: [Stem], _ ranks: Int, _ action: Bool, _ explain: Bool) throws -> [PackHit] {
        let perTitle = try ids.map { try articlePassages($0, stems, nSections: 2, action: action, explain: !action && explain) }
        var hits: [PackHit] = []
        var seen = Set<Int64>()
        func add(_ h: PackHit) { if seen.insert(h.chunkId).inserted { hits.append(h) } }
        perTitle.first?.prefix(2).forEach(add)
        for r in 0..<ranks { for p in perTitle where r < p.count { add(p[r]) } }
        return hits
    }

    /// Every lead vector in memory (int8, one row per article) with its norm, read once: the meaning path's scan.
    private struct LeadMatrix { var ids: [Int64]; var vecs: [Int8]; var norms: [Float]; var dims: Int }

    /// Nil until first read; then `.some(nil)` when the pack has no usable lead vectors.
    private var _leadMatrix: LeadMatrix?? = nil

    /// How many times the lead vectors were read (tests: a warm-up and the searches after it read them once).
    public var leadMatrixLoads: Int { lock.withLock { _leadMatrixLoads } }
    private var _leadMatrixLoads = 0

    /// Read once, on the warm-up or the first search, whichever comes first; the other waits for it (under the pack's lock).
    private var leadMatrix: LeadMatrix? {
        lock.withLock {
            if let m = _leadMatrix { return m }
            _leadMatrixLoads += 1
            let m = readLeadMatrix()
            _leadMatrix = .some(m)
            return m
        }
    }

    private func readLeadMatrix() -> LeadMatrix? {
        guard let rows = try? db.query("SELECT article_id, vec FROM lead_vecs", args: [], map: { ($0.long(0), $0.blob(1)!) }), !rows.isEmpty else { return nil }
        let dims = rows[0].1.count
        var ids = [Int64](repeating: 0, count: rows.count)
        var vecs = [Int8](repeating: 0, count: rows.count * dims)
        var norms = [Float](repeating: 0, count: rows.count)
        for (i, (id, v)) in rows.enumerated() {
            // A shorter row fails the whole read, like Kotlin's arraycopy inside runCatching.
            if v.count < dims { return nil }
            ids[i] = id
            var n = 0.0
            v.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                for d in 0..<dims { vecs[i * dims + d] = Int8(bitPattern: raw[d]) }
                for b in raw { let x = Int(Int8(bitPattern: b)); n += Double(x * x) }
            }
            norms[i] = Float(n.squareRoot())
        }
        return LeadMatrix(ids: ids, vecs: vecs, norms: norms, dims: dims)
    }

    /// The `pool` articles whose lead vector is closest to `queryVec`, at or above `floor`, closest first. A brute-force
    /// scan of every lead (49 K × 384 int8 ≈ 19 MB for the Encyclopedia core); the vectors are read on the first call.
    public func nearestLeads(_ queryVec: [Float], floor: Double, pool: Int) -> [(Int64, Double)] {
        lock.withLock {
            guard let m = leadMatrix else { return [] }
            // The same vector scanned again (a search's second pass with the same text, the same question asked twice): the
            // scan's result is remembered for the last few vectors.
            if let hit = scanMemo.first(where: { $0.floor == floor && $0.pool == pool && $0.vec == queryVec }) { return hit.result }
            let r = scanLeads(m, queryVec, floor: floor, pool: pool)
            _meaningScans += 1
            scanMemo.insert(Scan(vec: queryVec, floor: floor, pool: pool, result: r), at: 0)
            while scanMemo.count > Self.scanMemoSize { scanMemo.removeLast() }
            return r
        }
    }

    private struct Scan { var vec: [Float]; var floor: Double; var pool: Int; var result: [(Int64, Double)] }
    private var scanMemo: [Scan] = []
    private var _meaningScans = 0

    /// Meaning scans run (tests: a vector already scanned isn't scanned again).
    public var meaningScans: Int { lock.withLock { _meaningScans } }

    /// Loads what the first search would otherwise load (the lead vectors), so it can run when the app opens; idempotent.
    public func warmUp() { if hasLeadVecs { _ = leadMatrix } }

    private func scanLeads(_ m: LeadMatrix, _ queryVec: [Float], floor: Double, pool: Int) -> [(Int64, Double)] {
        guard pool > 0, queryVec.count == m.dims else { return [] }
        var qn = 0.0
        for x in queryVec { qn += Double(x * x) }
        let qNorm = qn.squareRoot()
        if qNorm == 0.0 { return [] }
        // java.util.PriorityQueue's min-heap on the cosine, so ties come out in Kotlin's order.
        var best = KotlinMinHeap<(Int64, Double)>(less: { $0.1 < $1.1 })
        m.vecs.withUnsafeBufferPointer { vecs in
            for i in m.ids.indices {
                if m.norms[i] == 0 { continue }
                var dot: Float = 0
                let off = i * m.dims
                for d in 0..<m.dims { dot += queryVec[d] * Float(vecs[off + d]) }
                let cos = Double(dot) / (Double(m.norms[i]) * qNorm)
                if cos < floor { continue }
                if best.count < pool { best.add((m.ids[i], cos)) }
                else if cos > best.peek!.1 { _ = best.poll(); best.add((m.ids[i], cos)) }
            }
        }
        return best.items.stableSorted { $0.1 > $1.1 }
    }

    /// The keyword shortlist and the meaning list merged by reciprocal rank (k = 60) per article. An article keeps its
    /// keyword passages; one only the meaning path found brings its lead passage.
    private func mergeByRank(_ keyword: [Candidate], _ meaning: [(Int64, Double)], _ meaningOnly: inout Set<Int64>) throws -> [Candidate] {
        var order: [Int64] = []
        var byArticle: [Int64: [Candidate]] = [:]
        for c in keyword {
            if byArticle[c.articleId] == nil { order.append(c.articleId) }
            byArticle[c.articleId, default: []].append(c)
        }
        var score: [Int64: Double] = [:]
        for (r, id) in order.enumerated() { score[id] = 1.0 / Double(Self.rrfK + r + 1) }
        for (r, (id, _)) in meaning.enumerated() { score[id] = (score[id] ?? 0.0) + 1.0 / Double(Self.rrfK + r + 1) }
        var out: [Candidate] = []
        let ranked = score.keys.sorted { a, b in score[a]! != score[b]! ? score[a]! > score[b]! : a > b }
        for id in ranked {
            if let own = byArticle[id] { out += own }
            else if let c = try leadCandidate(id, meaning.first { $0.0 == id }!.1) { out.append(c); meaningOnly.insert(c.chunkId) }
        }
        return out
    }

    /// The article's lead chunk as a candidate (after its "Key facts:" box when it has one).
    private func leadCandidate(_ articleId: Int64, _ score: Double) throws -> Candidate? {
        let rows = try db.query("SELECT id, start, end FROM chunks WHERE article_id = ? ORDER BY id LIMIT 2", args: [.integer(articleId)]) {
            ($0.long(0), $0.int(1), $0.int(2))
        }
        if rows.isEmpty { return nil }
        let a = try article(articleId)
        let lead = a.text.u16StartsWith("Key facts:", at: rows[0].1) && rows.count > 1 ? rows[1] : rows[0]
        return Candidate(chunkId: lead.0, articleId: articleId, start: lead.1, end: lead.2, score: score)
    }

    /// Cosine of each article's lead embedding to the question (articles without one are left out).
    public func leadSimilarity(_ ids: [Int64], _ queryVec: [Float]) throws -> [Int64: Double] {
        var seen = Set<Int64>(), distinct: [Int64] = []
        for i in ids where seen.insert(i).inserted { distinct.append(i) }
        return try leadVectors(distinct).mapValues { RagPure.cosineInt8(queryVec, $0) }
    }

    public func leadVectors(_ ids: [Int64]) throws -> [Int64: Data] {
        if ids.isEmpty { return [:] }
        let rows = try? lock.withLock {
            try db.query(
                "SELECT article_id, vec FROM lead_vecs WHERE article_id IN (\(ids.map { _ in "?" }.joined(separator: ",")))",
                args: ids.map { SqlValue.integer($0) }, map: { ($0.long(0), $0.blob(1)!) }
            )
        }
        var out: [Int64: Data] = [:]
        for (k, v) in rows ?? [] { out[k] = v }
        return out
    }

    /// The pack stores a vector for each passage (chunk_vecs) made by the search model with this GGUF SHA-256 (its
    /// meta.embeddingModelSha256): then those vectors can be compared with a question that model embedded.
    public func hasChunkVectorsFrom(_ searchModelSha256: String?) -> Bool {
        guard hasChunkVecs, let sha = searchModelSha256, !sha.isEmpty else { return false }
        return meta["embeddingModelSha256"] == sha
    }

    /// The stored int8 vectors of these passages (chunks.id), for those that have one. Primary-key reads: 24 cost about a millisecond.
    public func chunkVectors(_ ids: [Int64]) -> [Int64: Data] {
        if ids.isEmpty || !hasChunkVecs { return [:] }
        var seen = Set<Int64>(), distinct: [Int64] = []
        for i in ids where seen.insert(i).inserted { distinct.append(i) }
        let rows = try? lock.withLock {
            try db.query(
                "SELECT chunk_id, vec FROM chunk_vecs WHERE chunk_id IN (\(distinct.map { _ in "?" }.joined(separator: ",")))",
                args: distinct.map { SqlValue.integer($0) }, map: { r in r.blob(1).map { (r.long(0), $0) } }
            )
        }
        // A row without a vector is skipped (Kotlin's `!!` inside runCatching gave an empty map; a crash here would hit
        // every question).
        var out: [Int64: Data] = [:]
        for case let (k, v)? in rows ?? [] { out[k] = v }
        return out
    }

    /// Closes the pack's database (after a pack is removed or replaced).
    public func close() { db.close() }

    /// Index = articles.source code written by scripts/build-wiki-pack.mjs.
    static let sources: [PackSource] = [.enwiki, .enwikivoyage, .enwikibooks, .appropedia, .usgov, .eips, .ethspecs, .ethereumorg, .bips, .ptwiki,
        // Topic packs: public-domain texts from Wikisource, official law texts (statutes, gazettes), other open references.
        .wikisource, .lawtext, .reference,
    ]

    /// Keyword-index tokenizers a pack may name in meta.tokenizer (the builder's per-language choice).
    static let tokenizers: Set<String> = ["porter unicode61 remove_diacritics 2", "unicode61 remove_diacritics 2"]
    static let defaultTokenizer = "porter unicode61 remove_diacritics 2"
    /// Articles the meaning path brings (before the merge with the keyword shortlist).
    public static let meaningPool = 30
    /// Meaning scans remembered per pack (by vector).
    private static let scanMemoSize = 4
    /// Reciprocal-rank fusion constant.
    private static let rrfK = 60

    public static func open(db: any SqlDatabase, zstd: any Zstd) throws -> WikiPack {
        let meta = Dictionary(
            try db.query("SELECT key, value FROM meta") { ($0.string(0)!, $0.string(1) ?? "") }, uniquingKeysWith: { $1 }
        )
        if meta["format"] != "boar-knowledge-pack" || meta["formatVersion"] != "2" { throw PackError(description: "not a format-2 knowledge pack") }
        // The question is stemmed like the pack's index: a Portuguese pack has no English (Porter) stemmer.
        let tokenizer = meta["tokenizer"].flatMap { tokenizers.contains($0) ? $0 : nil } ?? defaultTokenizer
        try db.exec(
            """
            CREATE VIRTUAL TABLE IF NOT EXISTS temp.fts_v USING fts5vocab(main, fts, row);
            CREATE VIRTUAL TABLE IF NOT EXISTS temp.qtok USING fts5(x, tokenize='\(tokenizer)');
            CREATE VIRTUAL TABLE IF NOT EXISTS temp.qtok_v USING fts5vocab(temp, qtok, row);
            """
        )
        let tables = Set(try db.query("SELECT name FROM sqlite_master WHERE type = 'table'") { $0.string(0)! })
        var topicSources: [PackSource] = []
        if tables.contains("article_meta") {
            topicSources = try db.query("SELECT DISTINCT source FROM articles") { $0.int(0) }
                .compactMap { sources.indices.contains($0) ? sources[$0] : nil }.filter { $0 != .enwiki && $0 != .enwikivoyage && $0 != .ptwiki }
        }
        var indexed = 1.0
        if let s = meta["indexedChunks"], let d = Double(s), d != 0.0, !d.isNaN { indexed = d }
        var articles = Int64(meta["articles"] ?? "").flatMap { $0 > 0 ? $0 : nil }
        if articles == nil { articles = try db.query("SELECT COUNT(*) FROM articles") { $0.long(0) }.first }
        return WikiPack(
            db: db, zstd: zstd, meta: meta, nIndexed: indexed, hasRedirects: tables.contains("redirects"), hasDf: tables.contains("df"),
            hasMeta: tables.contains("article_meta"), topicSources: topicSources, wikiSource: meta["language"] == "pt" ? .ptwiki : .enwiki,
            articleCount: articles ?? 0, hasLeadVecs: tables.contains("lead_vecs"), hasChunkVecs: tables.contains("chunk_vecs")
        )
    }

    /// JavaScript's Number → string for the bm25 weights (2 → "2", 1.5 → "1.5").
    private static func jsNumber(_ x: Double) -> String { x == x.rounded(.down) && abs(x) < 1e15 ? String(Int64(x)) : "\(x)" }
}

/// java.util.PriorityQueue's binary min-heap (siftUp / siftDown as in the JDK), so a scan that keeps the best N and then
/// sorts them stably sees ties in the same order as the Kotlin code.
struct KotlinMinHeap<T> {
    private(set) var items: [T] = []
    let less: (T, T) -> Bool

    init(less: @escaping (T, T) -> Bool) { self.less = less }

    var count: Int { items.count }
    var peek: T? { items.first }

    mutating func add(_ x: T) {
        items.append(x)
        var k = items.count - 1
        while k > 0 {
            let parent = (k - 1) >> 1
            let e = items[parent]
            if !less(x, e) { break }
            items[k] = e
            k = parent
        }
        items[k] = x
    }

    mutating func poll() -> T? {
        guard let result = items.first else { return nil }
        let x = items.removeLast()
        let n = items.count
        if n > 0 {
            var k = 0
            let half = n >> 1
            while k < half {
                var child = 2 * k + 1
                var c = items[child]
                let right = child + 1
                if right < n && less(items[right], c) { child = right; c = items[child] }
                if !less(c, x) { break }
                items[k] = c
                k = child
            }
            items[k] = x
        }
        return result
    }
}

/// A small insertion-ordered cache (Kotlin's LinkedHashMap with removeEldestEntry): the oldest insertion goes first.
struct FifoCache<K: Hashable, V> {
    let max: Int
    private var map: [K: V] = [:]
    private var order: [K] = []

    init(max: Int) { self.max = max }

    subscript(key: K) -> V? {
        get { map[key] }
        set {
            if let newValue {
                if map.updateValue(newValue, forKey: key) == nil {
                    order.append(key)
                    if order.count > max { map.removeValue(forKey: order.removeFirst()) }
                }
            } else if map.removeValue(forKey: key) != nil {
                order.removeAll { $0 == key }
            }
        }
    }
}
