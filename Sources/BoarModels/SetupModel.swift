import Foundation

/// The answer model the setup wizard recommends, from the phone's RAM (port of `SetupModel.kt`, src/ui-android/setupModel.ts).
///
/// Measured (eval_scores, 2026-10-02): on a POCO F3 (8 GB, reads 7.3 GB) the 1.5B answers at 16-18 tok/s, while 4B-class
/// models ran at ~5 tok/s with 3.4-3.9 GB peak memory. On a POCO X6 Pro (12 GB, reads 10.7 GB) Android closed the
/// backgrounded app holding the 4B. So the 4B is recommended only from 12 GB phones; 8 GB phones get the 1.5B.
public enum SetupModel {
    /// 12 GB phones report about 10.7 GB, 8 GB phones about 7.3 GB.
    public static let recommendDefaultMinRamBytes: Int64 = 10 * 1024 * 1024 * 1024

    /// A 12 GB phone, as Android reports it (10 GiB and up): the 4B's tier, LFM2.5's pick, Ling's "fine from" RAM (its catalog
    /// `fineFromRamGiB` is the same 10) and Read more sources (`SearchArm.qualifies`). The one place for the rule.
    public static func twelveGbPhone(_ totalRamBytes: Int64) -> Bool { totalRamBytes >= recommendDefaultMinRamBytes }

    /// `language`: the setup language ("pt", "pt-BR", "en"; nil = unknown). A Portuguese user gets the catalog's Portuguese
    /// answer model on every phone (LFM3-1.7B-BR, adam Dec 8), unless it's too big for this phone; everyone else the RAM rule.
    public static func recommended(_ models: [CatalogAsset], totalRamBytes: Int64, language: String? = nil) -> CatalogAsset? {
        let lang = language.map { String($0.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)[0].split(separator: "_", maxSplits: 1, omittingEmptySubsequences: false)[0]).lowercased() }
        if let lang, let own = models.first(where: { $0.kind == .llm && $0.language == lang && !tooBigForPhone($0, totalRamBytes: totalRamBytes) }) { return own }
        let tier: AnswerTier = twelveGbPhone(totalRamBytes) ? .default : .compact
        // The tier's model in no particular language (Qwen3), not a language's own.
        return models.first { $0.answerTier == tier && $0.language == nil } ?? models.first { $0.answerTier == tier } ?? models.first
    }

    /// Whether setup's note "the best-answers model may not run well on this phone" explains `rec`: the light tier picked for
    /// the phone's memory, not a language's own model (LFM3-BR for Portuguese, also light, picked on any phone).
    public static func compactForMemory(_ rec: CatalogAsset?) -> Bool { rec?.answerTier == .compact && rec?.language == nil }

    /// True when the model is bigger than this phone is recommended for: it may be slow or closed in the background.
    /// The 4B (2.5 GB) is heavy under 12 GB, as measured above; that is a file over a quarter of the RAM, which the same rule
    /// applies to the other catalog models (7-8B, ~5 GB: heavy on a 12 GB phone too). Never the compact tier.
    public static func heavyForPhone(_ model: CatalogAsset, totalRamBytes: Int64) -> Bool {
        if model.answerTier == .compact || totalRamBytes <= 0 { return false }
        if model.answerTier == .default || model.pick != nil { return !twelveGbPhone(totalRamBytes) }
        if let fine = model.fineFromRamGiB { return totalRamBytes < Int64(fine) * 1024 * 1024 * 1024 }
        return model.sizeBytes > totalRamBytes / 4
    }

    /// Too big for this phone, not just heavy: an answer model whose file is over half the RAM (adam, Dec 3: on the 8 GB F3,
    /// LFM2.5 8B took 2 min 20 s for two sentences, "hide those models high memory so user even dont try"). The Model Catalog
    /// folds it under "Too big for this phone" and setup doesn't offer it. The 4B on an 8 GB phone is heavy, not too big; on a
    /// 12 GB phone (reads 10.7 GB) no catalog model is. Never when the RAM is unknown, never the compact tier.
    public static func tooBigForPhone(_ model: CatalogAsset, totalRamBytes: Int64) -> Bool {
        model.kind == .llm && model.answerTier != .compact && totalRamBytes > 0 && model.sizeBytes > totalRamBytes / 2
    }

    /// Setup's answer models: those that fit this phone, plus any already on it (`present`, by id).
    public static func forSetup(_ models: [CatalogAsset], totalRamBytes: Int64, present: Set<String>) -> [CatalogAsset] {
        models.filter { !tooBigForPhone($0, totalRamBytes: totalRamBytes) || present.contains($0.id) }
    }

    /// A second suggestion (the catalog's `pick`) on phones of 12 GB and up: LFM2.5 8B answered at about 13 tok/s on a 12 GB
    /// phone (Oct 18), while an 8 GB phone closed the app after switching to it (chaos run 13, Oct 20).
    public static func picked(_ model: CatalogAsset, totalRamBytes: Int64) -> Bool { model.pick != nil && twelveGbPhone(totalRamBytes) }

    /// The model to download: the user's pick, else one already on the phone, else the recommended one.
    public static func toInstall(_ models: [CatalogAsset], present: Set<String>, totalRamBytes: Int64, chosenId: String? = nil) -> CatalogAsset? {
        models.first { $0.id == chosenId } ?? models.first { present.contains($0.id) } ?? recommended(models, totalRamBytes: totalRamBytes)
    }
}
