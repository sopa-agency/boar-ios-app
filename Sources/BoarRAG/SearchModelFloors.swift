/// The similarity floors of one search (embedding) model. Cosines are on each model's own scale: bge-small's unrelated
/// passages score ~0.3–0.5, granite-embedding-97m-multilingual-r2's ~0.67, so a floor set for one model doesn't filter
/// for the other. A model is named by its GGUF's SHA-256, the same key a pack records in meta.embeddingModelSha256.
/// Port of SearchModelFloors.kt.
public struct SearchModelFloors: Sendable, Equatable {
    /// A knowledge-base or format-1 meaning hit counts at all (`RetrievalParams.minSemanticSimilarity`).
    public var minSemanticSimilarity: Double
    /// A knowledge-base or format-1 hit can reach the model (`RetrievalParams.answerMinSimilarity`).
    public var answerMinSimilarity: Double
    /// A format-2 pack's keyword hit is kept on its article's lead similarity alone (`WikiPackText.semanticKeep`).
    public var packSemanticKeep: Double
    /// A format-2 pack's meaning path: articles whose lead vector is at least this close to the question are candidates,
    /// and a keyword hit under it is dropped. Nil: no meaning path, keyword hits kept as before (bge-small: never
    /// calibrated for pack leads).
    public var packMeaningFloor: Double?
    /// The model's GGUF SHA-256, as packs record it in meta.embeddingModelSha256: a pack's passage vectors (chunk_vecs) are
    /// compared with the question's only when they come from this model (Retriever, V24).
    public var modelSha256: String?

    public init(
        minSemanticSimilarity: Double, answerMinSimilarity: Double, packSemanticKeep: Double, packMeaningFloor: Double?, modelSha256: String? = nil
    ) {
        self.minSemanticSimilarity = minSemanticSimilarity; self.answerMinSimilarity = answerMinSimilarity
        self.packSemanticKeep = packSemanticKeep; self.packMeaningFloor = packMeaningFloor; self.modelSha256 = modelSha256
    }

    /// bge-small-en-v1.5 Q8_0, the app's search model: today's floors, unchanged.
    public static let bgeSmallSha256 = "ec38e8da142596baa913124ae50550de284b6916bf59577ef2f0cb9660c2f514"
    /// granite-embedding-97m-multilingual-r2 Q8_0 (the topic packs' model).
    public static let graniteR2Sha256 = "bf3cc11131dffc2b0b60aa5cfbbba02e025ca084361e92d5d246cbe1f4ba0947"

    public static let bgeSmall = SearchModelFloors(
        minSemanticSimilarity: RagPure.minSemanticSimilarity,
        answerMinSimilarity: RagPure.answerMinSimilarity,
        packSemanticKeep: WikiPackText.semanticKeep,
        packMeaningFloor: nil,
        modelSha256: bgeSmallSha256
    )

    /// Measured 2 Dec 2026 on the desktop (EN 60 + PT 30, the built-in knowledge base, the Encyclopedia core pair):
    /// - knowledge base: 0.77 and 0.84 let through as many question-passage pairs as bge's 0.55 and 0.7 do (90
    ///   questions × 5,378 passages);
    /// - packs: the questions' best lead cosine is mostly 0.86–0.95 when the pack holds the answer and 0.79–0.88 when
    ///   it can't (crypto specs, restaurants, arithmetic). Swept 0.84–0.87: 0.84 keeps the most right articles (EN
    ///   35/48, PT 21/25) with 12 of 16 unanswerable questions getting no pack text; higher floors lose answerable
    ///   questions (0.87: 29/48) for 2 more "no source".
    public static let graniteR2 = SearchModelFloors(
        minSemanticSimilarity: 0.77,
        answerMinSimilarity: 0.84,
        packSemanticKeep: 0.88,
        packMeaningFloor: 0.84,
        modelSha256: graniteR2Sha256
    )

    private static let bySha: [String: SearchModelFloors] = [bgeSmallSha256: bgeSmall, graniteR2Sha256: graniteR2]

    /// The floors of the model with this GGUF SHA-256; an unknown model keeps bge-small's (today's behaviour). Their
    /// modelSha256 is then bge-small's, which no pack of the unknown model records: its passage vectors are never used.
    public static func forModel(_ sha256: String?) -> SearchModelFloors { sha256.flatMap { bySha[$0] } ?? bgeSmall }
}

extension RetrievalParams {
    /// These params with the model's knowledge-base floors where none was set. Floors set by hand (a custom mode) are kept
    /// as they are, even when they equal bge-small's.
    public func withModelFloors(_ floors: SearchModelFloors) -> RetrievalParams {
        var p = self
        p.minSemanticFloor = minSemanticFloor ?? floors.minSemanticSimilarity
        p.answerMinFloor = answerMinFloor ?? floors.answerMinSimilarity
        return p
    }
}
