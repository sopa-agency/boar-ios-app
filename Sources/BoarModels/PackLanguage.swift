import Foundation

/// The knowledge-pack list's language filter, All / PT / EN (adam, Dec 7). Pure, so it's unit-tested (PackLanguage.kt).
public enum PackLanguage {
    public enum Filter: Sendable, CaseIterable { case all, pt, en }

    /// `items` whose `CatalogAsset.language` matches `filter`, in their order; `.all` keeps every item.
    public static func apply(_ items: [CatalogAsset], _ filter: Filter) -> [CatalogAsset] {
        switch filter {
        case .all: items
        case .pt: items.filter { $0.language == "pt" }
        case .en: items.filter { $0.language == "en" }
        }
    }
}
