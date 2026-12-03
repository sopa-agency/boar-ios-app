import Foundation

/// Packs in more than one language installed (both Encyclopedia cores): a question's own language's packs rank first,
/// and another language's pack hits fill only the places left after them (t9 0610: with both cores a Portuguese question
/// got English articles above the Portuguese ones, held-out PT right-article 14/38 with the PT core alone, 9/38 with
/// both). Order, not weight: the packs' scores are each pack's own ranking and don't compare across languages, and the
/// PT-to-EN lexicon gives English names an exact-title match no Portuguese article can beat on score.
///
/// The knowledge base, format-1 packs and packs without meta.language (older packs, wiki-vital5, converted ones) never
/// move. With no pack in the question's language (a Portuguese question, the English core only) nothing moves either:
/// the English pack is then all there is, and the lexicon is how the question finds it. Port of PackLanguageOrder.kt.
public struct PackLanguageOrder: Sendable {
    private let prefixes: [String]
    private let otherPacks: Set<String>

    private init(language: String, packLanguage: [(String, String)]) {
        prefixes = packLanguage.filter { $0.1 != language }.map { "pack:\($0.0):" }
        otherPacks = Set(packLanguage.filter { $0.1 != language }.map(\.0))
    }

    /// The pack `id` is in another language than the question's (its hits are `otherLanguage`).
    public func otherLanguagePack(_ id: String) -> Bool { otherPacks.contains(id) }

    /// A hit from a pack in another language than the question's.
    public func otherLanguage(_ c: Chunk) -> Bool { prefixes.contains { c.chunkId.hasPrefix($0) } }

    /// `chunks` with the other language's pack hits after everything else, each part in its own order.
    public func questionLanguageFirst(_ chunks: [Chunk]) -> [Chunk] {
        chunks.filter { !otherLanguage($0) } + chunks.filter { otherLanguage($0) }
    }

    /// The order for `query` over `packs`, or nil when nothing moves (one language installed, or the question's can't be told).
    public static func of(_ query: String, _ packs: [OpenPack]) -> PackLanguageOrder? {
        // Kotlin's toMap(): the last pack with an id wins, in first-seen order.
        var languages: [(String, String)] = []
        for p in packs {
            guard case .format2(let id, let pack) = p, let lang = normalize(pack.meta["language"]) else { continue }
            if let i = languages.firstIndex(where: { $0.0 == id }) { languages[i].1 = lang } else { languages.append((id, lang)) }
        }
        if Set(languages.map(\.1)).count < 2 { return nil }
        guard let lang = questionLanguage(query), languages.contains(where: { $0.1 == lang }) else { return nil }
        return PackLanguageOrder(language: lang, packLanguage: languages)
    }

    /// "pt", "pt-BR", "PT" read as "pt"; blank as none.
    public static func normalize(_ language: String?) -> String? {
        guard let language else { return nil }
        var s = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let i = s.firstIndex(of: "-") { s = String(s[..<i]) }
        if let i = s.firstIndex(of: "_") { s = String(s[..<i]) }
        return s.isEmpty ? nil : s
    }

    /// The language search reads `query` in: Portuguese when search already treats it so (the lexicon path), else
    /// the answer's clear language, else the app's setting when it is set; nil when none tells (no reordering).
    public static func questionLanguage(_ query: String) -> String? {
        if RagPure.searchesInPortuguese(query) { return "pt" }
        switch AnswerLanguage.clear(query) {
        case .pt: return "pt"
        case .en: return "en"
        case .other: return nil
        case nil: return normalize(AnswerLanguage.appLanguage)
        }
    }
}
