import Foundation

/// Knowledge packs by topic (adam, Dec 7, from the portal's mockup-knowledge-packs): setup's topic pills and the topic
/// filter in Knowledge. The topic comes from the pack's id in the naming scheme, `<scope>-<topic>-<lang>-<depth>-r2`
/// (boar-pack-builder docs/NAMING.md); the encyclopedia packs (Essential, Vital Articles, the Portuguese core) are one
/// topic, `general`. Pure, so it's unit-tested (port of PackTopic.kt).
public enum PackTopic {
    public static let general = "general"
    private static let encyclopedia: Set<String> = ["essential", "vital5", "core"]

    /// "wiki-arts-en-topic-r2" → "arts", "mixed-home-diy-en-topic-r2" → "home-diy"; nil for an id outside the scheme.
    public static func key(_ id: String) -> String? {
        let p = id.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        if p.count < 5 || p.last != "r2" { return nil }
        let topic = p[1..<(p.count - 3)].joined(separator: "-")
        return encyclopedia.contains(topic) ? general : topic
    }

    /// A language tag's primary subtag, lower-cased: "pt-BR" and "pt_BR" are "pt".
    static func primarySubtag(_ language: String) -> String {
        String(language.prefix { $0 != "-" }.prefix { $0 != "_" }).lowercased()
    }

    /// The language packs are offered in: "pt" for Portuguese ("pt-BR" too), English for any other or unknown.
    public static func packLanguage(_ language: String?) -> String {
        language.map(primarySubtag) == "pt" ? "pt" : "en"
    }

    /// The topic packs setup offers as pills: the catalog's packs in the user's language, in catalog order, not `general`.
    public static func offered(_ catalog: Catalog, language: String?) -> [CatalogAsset] {
        let lang = packLanguage(language)
        return catalog.corpusCatalog.filter { a in
            guard a.language == lang, let k = key(a.id) else { return false }
            return k != general
        }
    }

    /// A pill's text: the pack's title without its trailing "(English)" / "(inglês)".
    public static func shortTitle(_ label: String) -> String {
        label.replacing(/\s*\([^()]*\)\s*$/, with: "")
    }

    /// `items` of one `topic`, in their order; nil keeps every item.
    public static func filter(_ items: [CatalogAsset], topic: String?) -> [CatalogAsset] {
        guard let topic else { return items }
        return items.filter { key($0.id) == topic }
    }

    /// `items` of any of `topics`, in their order; none keeps every item.
    public static func filter(_ items: [CatalogAsset], topics: Set<String>) -> [CatalogAsset] {
        topics.isEmpty ? items : items.filter { key($0.id).map(topics.contains) ?? false }
    }

    /// The topics of `items`, once each, `general` first, the rest in catalog order.
    public static func keys(_ items: [CatalogAsset]) -> [String] {
        var seen = Set<String>(), out: [String] = []
        for k in items.compactMap({ key($0.id) }) where seen.insert(k).inserted { out.append(k) }
        // sortedBy is stable.
        return out.enumerated().sorted { l, r in
            let a = l.element == general ? 0 : 1, b = r.element == general ? 0 : 1
            return a != b ? a < b : l.offset < r.offset
        }.map(\.element)
    }
}
