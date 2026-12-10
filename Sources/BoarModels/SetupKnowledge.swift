import Foundation

/// Setup's knowledge step (rc3, spec §7, adam: option b): the two packages looked the same (5.2 GB and 5.4 GB) because the
/// models are almost all of the download; the real difference is the Wikipedia Vital Articles pack (about 164 MB). So
/// everyone with the space gets the Encyclopedia without being asked, and the choice shows only when it doesn't fit,
/// with the difference spelled out (SetupKnowledge.kt).
public enum SetupKnowledge {
    /// No choice to make: the Encyclopedia fits the free space (`encyclopediaShortfall` 0). Unknown space asks.
    public static func skipChoice(encyclopediaShortfall: Int64?) -> Bool { encyclopediaShortfall == 0 }

    /// What the Encyclopedia adds over Essential: its packs Essential doesn't have, by their catalog sizes.
    public static func extraBytes(essential: [CatalogAsset], encyclopedia: [CatalogAsset]) -> Int64 {
        encyclopedia.filter { e in !essential.contains { $0.id == e.id } }.reduce(0) { $0 + $1.sizeBytes }
    }

    /// A package's knowledge packs, plus the picked `topics`, each counted once, without the models (adam, Dec 7): the
    /// card's size with no topics, the install button's total with them.
    public static func packsBytes(_ assets: [CatalogAsset], topics: [CatalogAsset] = []) -> Int64 {
        var seen = Set<String>()
        return (assets + topics).filter { $0.kind == .corpus && seen.insert($0.id).inserted }.reduce(0) { $0 + $1.sizeBytes }
    }
}
