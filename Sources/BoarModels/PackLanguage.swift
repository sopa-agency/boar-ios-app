import Foundation

/// The knowledge-pack list's language filter, All / PT / EN (adam, Dec 7). Pure, so it's unit-tested (PackLanguage.kt).
public enum PackLanguage {
    public enum Filter: Sendable, CaseIterable { case all, pt, en }

    /// The Knowledge page's filter at first: the app's language (adam, Dec 8), PT for Portuguese, EN for any other.
    public static func defaultFor(_ appLanguage: String?) -> Filter {
        let lang = appLanguage?.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).first?.split(separator: "_", maxSplits: 1, omittingEmptySubsequences: false).first
        return lang?.lowercased() == "pt" ? .pt : .en
    }

    /// `items` whose `CatalogAsset.language` matches `filter`, in their order; `.all` keeps every item.
    public static func apply(_ items: [CatalogAsset], _ filter: Filter) -> [CatalogAsset] {
        switch filter {
        case .all: items
        case .pt: items.filter { $0.language == "pt" }
        case .en: items.filter { $0.language == "en" }
        }
    }
}
