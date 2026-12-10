import Foundation
import os

/// A health or first-aid question by its meaning (health-meaning-20261205). The health route and the health words
/// (`NothingRelevant.isHealth`) catch questions that name the thing; on fresh questions in everyday words they found 26%
/// and 33% of health questions (43% and 50% of first aid): "my 2 year old just drank some of the blue stuff under the
/// sink", "grandma hit her head and keeps asking the same thing". The search already embeds the question with the
/// search model; here that vector meets one learned direction (`WEIGHTS`, a logistic regression on 933 labelled EN/PT
/// questions and prototypes, v3 of health-tune-20261206): one dot product, no extra embedding.
///
/// Measured on the desktop with granite r2, held-out (a set written apart from the training data, 80 health and 120
/// non-health questions): route, words or meaning found 78 of 80 health questions and all 40 first-aid ones; route or
/// words alone found 26 and 20. False alarms rose from 9 to 16 of 120 (half the set is health-sounding near-misses; the
/// meaning's own were pet care, "that beat is sick", a PC virus, an overheating laptop). A false alarm only swaps in
/// the first-aid wording of the "nothing relevant" note. It misses suicidal thoughts said without health words more
/// often than anything else; the route has no crisis words either.
///
/// v3 (Dec 6) added pets, gadgets, slang and metaphors as negatives and the [GATE]. On a third fresh held-out set it
/// found the same first aid as v2 (36 of 40; it misses drain cleaner on an arm and, in Portuguese, hot oil, a seizure, a
/// fallen man's hip) with half the false alarms (12 instead of 25 of 120), still above the 3% wanted.
///
/// Only for the search model it was trained on (granite r2, 384 dimensions); with any other model no question is
/// health by meaning. Off: the route and the words alone, as before.
///
/// Port of HealthMeaning.kt.
public enum HealthMeaning {
    private static let on = OSAllocatedUnfairLock(initialState: true)

    /// The switch, read by `NothingRelevant.healthNote`.
    public static var enabled: Bool {
        get { on.withLock { $0 } }
        set { on.withLock { $0 = newValue } }
    }

    /// The search model whose vectors `WEIGHTS` reads.
    public static let MODEL_SHA256 = SearchModelFloors.graniteR2Sha256

    /// The score from which a question is health by its meaning alone (health-tune-20261206, v3).
    public static let THRESHOLD = 0.35

    /// The score a question the route or the health words catch must still reach: below it the meaning overrules them
    /// ("the stock market is bleeding", a bleach stain). On a fresh held-out set it halved the false alarms (25 to 12 of
    /// 120) with the same first aid found (36 of 40).
    public static let GATE = -0.25

    static let BIAS: Float = -1.63254

    /// The learned direction, for L2-normalized granite r2 question vectors.
    static let WEIGHTS: [Float] = [
        -1.37996, 0.78935, -1.69123, 1.74177, -0.79544, 0.93939, -0.28948, -1.04845,
        2.78250, -1.13223, 0.76073, 1.16252, -2.40188, -0.95964, -0.50149, 0.08703,
        -1.51978, 0.30795, 2.22280, 0.40339, -0.41088, 0.21586, -1.07647, -0.56835,
        0.93795, 0.94519, 0.30366, 0.42551, -1.32213, 0.37597, 1.33469, -0.83257,
        0.05472, 0.45599, -0.06995, 1.40459, 0.10202, -1.11784, 0.05873, 0.22067,
        0.30819, -2.35784, -2.17674, -0.61602, 0.45536, -0.30115, 0.15898, 3.12064,
        -0.02005, -0.93512, -2.28725, 1.72688, 0.82881, 0.88613, -0.11356, 2.03595,
        0.08459, -0.99771, 0.24363, 0.66578, 0.53451, 0.17236, 1.55436, -0.66230,
        -0.25209, 1.02212, 0.20346, 1.45810, -1.46581, -0.61580, 0.43321, -0.30102,
        -0.77925, -2.41949, -1.04403, 0.51340, -0.95157, 0.46268, 1.78636, -0.14280,
        1.16441, 0.94652, 1.02417, 0.48389, 0.86700, 1.38573, 0.91002, 0.73531,
        -0.00152, -0.11126, -1.27339, -0.53997, -0.52044, 0.17171, 0.38974, 1.17646,
        0.79784, -0.66909, -1.27543, -0.90607, 1.29873, 1.20151, 0.99061, -0.86885,
        -0.31972, 2.40829, 0.59272, -1.39065, -1.73525, -0.25913, -2.30382, -0.64263,
        -0.49716, -0.81022, -0.19104, -0.67283, 0.84028, 0.42292, 0.53946, 0.53151,
        0.42663, 1.67728, 0.89592, -2.12172, 0.79871, -1.07014, -1.35044, -0.06369,
        2.16763, -0.99704, 0.96441, 3.26087, 0.51182, -0.95166, 0.22630, 0.01362,
        2.00899, 2.26667, -2.81907, -0.70289, 2.25713, -0.44675, -0.08913, 2.02135,
        -0.22404, 0.57546, -3.92580, 1.06334, -0.31128, 0.76447, -1.11803, 0.19361,
        1.17040, 0.50466, -1.10039, -0.15273, 0.30136, 0.06865, -0.76143, 1.64229,
        1.21711, -0.08701, 1.49377, 0.50437, 0.34917, -0.97913, 0.40984, 0.61766,
        -0.35333, -0.49755, -2.78400, -0.09705, 0.32625, 0.15689, 1.19547, -0.48276,
        1.25352, 0.89574, 0.74990, 0.71756, 1.89005, -0.94471, 0.94448, -0.36869,
        -0.20512, 0.68380, -0.23487, -0.32390, 1.24238, -0.26260, 1.13577, -0.28423,
        -0.27567, -0.82546, -0.46045, 0.41211, 0.52175, -0.98089, -1.21670, -1.89497,
        -1.65273, -0.40721, 0.36945, 0.51917, 1.24009, 0.43803, -0.13820, 1.19745,
        -0.78095, -1.35348, -1.04734, 0.27911, 0.94931, 1.16898, 1.36872, 3.24422,
        -1.18295, 0.36173, -0.32167, -0.33270, 0.64588, -0.14986, 0.68234, 0.64837,
        0.76296, 0.39041, 0.65654, 0.48959, -0.86057, -1.21940, -0.88986, -0.88570,
        -0.86068, 0.11132, 0.87220, -0.80825, 0.48020, -0.25283, -0.34318, -0.70556,
        0.02474, -0.57385, -1.10993, -1.03717, 0.37998, -0.48459, 1.02027, -0.38394,
        0.61717, 0.21400, 0.15295, -0.92015, -0.34113, -0.69208, -0.19248, 2.60550,
        -0.39740, -0.26684, 1.46136, -0.45461, 0.75557, 1.06281, -0.41408, 0.33344,
        -0.13215, -0.70440, -2.33512, 1.91294, -0.18547, 0.49262, -1.18014, 0.00661,
        -1.54654, 1.28175, -0.68323, 2.18815, -0.91456, 0.55967, -0.60164, -0.34214,
        -1.33882, 0.53796, 0.90985, -0.85522, -0.37699, -1.27399, 0.54151, 0.27393,
        -0.58978, 0.49324, -1.66882, 0.76533, 0.76113, -0.15530, 0.45422, 0.74483,
        0.52303, -0.86030, -1.05897, -0.90023, -0.16030, 0.09649, -0.87978, 0.36257,
        0.13713, 1.55875, -0.74974, -0.90073, -1.25202, -0.03217, 0.20891, -1.18145,
        0.37128, -0.52106, 0.67741, -1.23732, 0.17866, 0.41633, 0.63818, 0.75971,
        0.14796, 0.58273, 0.23656, -0.09101, 1.29170, 0.93247, -0.59947, -1.97105,
        -0.98152, 1.64240, -0.51737, -0.10065, 1.03848, 0.35243, -1.10191, -0.73448,
        0.28701, -0.21551, 0.08477, -1.38962, 1.38957, -1.37854, -0.76888, 1.45465,
        0.25611, -2.49344, -0.58638, -2.99170, 0.22544, -2.81319, 0.70117, 0.83531,
        0.12386, -1.02754, 0.34046, -0.26611, -0.50357, 0.53839, -1.40421, -0.07382,
        0.39960, -0.41313, -2.18266, -0.07275, 1.13955, 0.58834, -2.16163, 0.59651,
        -1.56243, 1.18350, 1.68891, -1.58917, -0.60086, -0.11156, -0.10814, 1.61389,
        0.48869, 0.86510, 0.40179, 0.41330, -1.37245, -1.78944, -0.72652, -0.57002,
    ]

    /// `vec`'s score: above `THRESHOLD` is health. Float products added in Double, as the Kotlin does.
    static func score(_ vec: [Float]) -> Double {
        var dot = Double(BIAS)
        for i in WEIGHTS.indices { dot += Double(WEIGHTS[i] * vec[i]) }
        return dot
    }

    /// `vec`, from the search model `modelSha256`, is a health question's (false when off, for another model, or without a vector).
    public static func isHealth(_ vec: [Float]?, _ modelSha256: String?) -> Bool {
        guard enabled, let vec, modelSha256 == MODEL_SHA256, vec.count == WEIGHTS.count else { return false }
        return score(vec) >= THRESHOLD
    }

    /// Scores of recent searches that sent nothing, by the text searched (a few kept; nil: no usable vector).
    private static let scores = OSAllocatedUnfairLock(initialState: [(String, Double?)]())

    /// Called by the search with the vector it already computed for `text`.
    public static func remember(_ text: String, _ vec: [Float]?, _ modelSha256: String?) {
        let v: Double? = if let vec, modelSha256 == MODEL_SHA256, vec.count == WEIGHTS.count { score(vec) } else { nil }
        scores.withLock { s in
            s.removeAll { $0.0 == text }
            s.append((text, v))
            if s.count > 8 { s.removeFirst() }
        }
    }

    /// The remembered score of `text`'s search (nil: off, never searched, or no vector from the trained model).
    public static func scoreOf(_ text: String) -> Double? {
        if !enabled { return nil }
        return scores.withLock { s in
            guard let i = s.firstIndex(where: { $0.0 == text }) else { return nil }
            let e = s.remove(at: i)
            s.append(e)
            return e.1
        }
    }

    /// The search of `text` found nothing and its vector reads as health (and the switch is on).
    public static func verdict(_ text: String) -> Bool { scoreOf(text).map { $0 >= THRESHOLD } == true }

    /// Health by the route or the words (`byWords`) and the meaning of `text`'s search together: the meaning alone from
    /// `THRESHOLD`, the route or the words only when the meaning reaches `GATE`; without a score, the route or the words.
    public static func gated(_ text: String, byWords: Bool) -> Bool {
        guard let s = scoreOf(text) else { return byWords }
        return s >= THRESHOLD || (byWords && s >= GATE)
    }

    public static func clear() { scores.withLock { $0.removeAll() } }
}
