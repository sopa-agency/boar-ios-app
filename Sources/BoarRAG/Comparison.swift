import Foundation

/// The two sides of an obvious comparison question, in English or Portuguese (adam, X6, Dec 3: "Brasil e Rússia
/// comparados" quoted Russia twice and Brazil never). The search looks each side up by name and compression keeps both
/// sides' passages, so neither drops out. Only plain patterns: a question that doesn't match one is searched as before.
/// Port of Comparison.kt.
public enum Comparison {
    private static let end = "\\s*(?:[,;:?.!]|\\s+(?:and|e)\\s+(?:by|por)\\b|$)"
    // A side is a name, not a clause: at most five words.
    private static let side = "((?:[^\\s,;:?.!]+\\s+){0,4}?[^\\s,;:?.!]+)"
    private static let patterns: [Rx] = [
        // English
        Rx("(?i)\\bdifferences?\\s+between\\s+\(side)\\s+and\\s+\(side)\(end)"),
        Rx("(?i)\\bcompare\\s+\(side)\\s+(?:and|with|to)\\s+\(side)\(end)"),
        Rx("(?i)^(?:compare\\s+)?\(side)\\s+(?:vs\\.?|versus)\\s+\(side)\(end)"),
        Rx("(?i)^which\\b[^,]*,\\s*\(side)\\s+or\\s+\(side)\(end)"),
        Rx("(?i)^(?:is|are|does|do|was|were|did)\\s+\(side)\\s+(?:have\\s+|has\\s+)?(?:more|less|fewer|\\w{2,}er)\\b(?:\\s+\\w+)?\\s+than\\s+\(side)\(end)"),
        Rx("(?i)\\bhow\\s+(?:did|does|do)\\s+\(side)\\s+differ\\s+from\\s+\(side)\(end)"),
        // Portuguese
        Rx("(?i)\\bdiferen[çc]as?\\s+entre\\s+\(side)\\s+e\\s+\(side)\(end)"),
        Rx("(?i)\\bcompar(?:e|ar|ando)\\s+\(side)\\s+(?:e|com)\\s+\(side)\(end)"),
        Rx("(?i)^\(side)\\s+(?:e|x|vs\\.?|versus)\\s+\(side)\\s+comparad[oa]s\\b"),
        Rx("(?i)^\(side)\\s+(?:x|vs\\.?|versus)\\s+\(side)\(end)"),
        Rx("(?i)^(?:qual|quem)\\b[^,]*,\\s*\(side)\\s+ou\\s+\(side)\(end)"),
        Rx("(?i)^\(side)\\s+(?:é|e|são|tem|têm|possui)\\s+(?:mais|menos|maior|menor)\\b(?:\\s+\\p{L}+)?\\s+(?:que|do\\s+que)\\s+\(side)\(end)"),
    ]
    private static let article = Rx("(?i)^(?:the|a|an|o|a|os|as|um|uma)\\s+")

    public static func sides(_ query: String) -> (String, String)? {
        let q = kotlinTrim(query)
        for p in patterns {
            guard let m = p.find(q) else { continue }
            let a = kotlinTrim(article.replace(m.group(1) ?? "", with: ""))
            let b = kotlinTrim(article.replace(m.group(2) ?? "", with: ""))
            if !a.isEmpty && !b.isEmpty && a.lowercased() != b.lowercased() { return (a, b) }
        }
        return nil
    }

    /// The English article names of a Portuguese comparison's sides, each side read on its own: a one-word side is a name
    /// there ("Brasil", "leão"), where the whole question's names pass skips short words that aren't capitalized mid-sentence.
    public static func englishSideNames(_ query: String, _ lexicon: PtLexicon.Lexicon) -> [String] {
        guard let (a, b) = sides(query) else { return [] }
        var seen = Set<String>(), out: [String] = []
        for s in [a, b] {
            if let n = PtLexicon.englishNamesIn(s, lexicon, max: 1).first, seen.insert(n).inserted { out.append(n) }
        }
        return out
    }

    /// The passages compression keeps for a comparison, one per side, so a side whose text shares no word with the question
    /// (an English article for a Portuguese question) isn't cut. A side is the first passage whose title has its words;
    /// a side no title matches (a Portuguese name, "Brasil") takes the first other article among the search's first two,
    /// never a disambiguation list. Empty for any other question.
    public static func pinnedSides(_ query: String, _ chunks: [Chunk]) -> Set<String> {
        guard let (a, b) = sides(query) else { return [] }
        let usable = chunks.filter { !Retriever.isDisambiguation($0) }
        func titleMatches(_ side: String, _ c: Chunk) -> Bool {
            let want = Set(Compress.tokenizeTerms(side)), have = Set(Compress.tokenizeTerms(c.title))
            return !want.isEmpty && !have.isEmpty && (have.isSuperset(of: want) || want.isSuperset(of: have))
        }
        var picks: [Chunk?] = [nil, nil]
        func taken(_ c: Chunk) -> Bool { picks.contains { $0?.title == c.title } }
        for (i, side) in [a, b].enumerated() { picks[i] = usable.first { titleMatches(side, $0) && !taken($0) } }
        var seenTitles = Set<String>(), leading: [Chunk] = []
        for c in usable where seenTitles.insert(kotlinTrim(c.title).lowercased()).inserted { leading.append(c) }
        leading = Array(leading.prefix(2))
        for i in picks.indices where picks[i] == nil { picks[i] = leading.first { !taken($0) } }
        return Set(picks.compactMap { $0?.chunkId })
    }
}
