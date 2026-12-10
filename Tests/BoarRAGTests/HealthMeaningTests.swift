import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// The meaning-based health detector (health-meaning-20261205): the question's vector from the search model, already
/// computed for the search, against one learned direction. Fixed vectors here, no embedding model.
/// Port of HealthMeaningTest.kt (its answer-path test is in BoarAnswerTests/NothingRelevantAnswerTests).
extension NothingRelevantGlobals {
    @Suite struct HealthMeaningTests {
        typealias F = NothingRelevantFixtures

        init() { F.restore() }

        /// A unit vector along the detector's direction: as health as a question can be.
        static func towards(_ sign: Float = 1) -> [Float] {
            let w = HealthMeaning.WEIGHTS
            let norm = Float(w.reduce(0.0) { $0 + Double($1 * $1) }.squareRoot())
            return w.map { sign * $0 / norm }
        }

        /// A vector whose score is `target` exactly.
        static func scored(_ target: Double) -> [Float] {
            let w = HealthMeaning.WEIGHTS
            let sq = w.reduce(0.0) { $0 + Double($1 * $1) }
            let c = Float((target - Double(HealthMeaning.BIAS)) / sq)
            return w.map { c * $0 }
        }

        static let wordy = "the stock market is bleeding today, should i sell"
        // No health word and no health route: only the meaning can tell.
        static let plain = "my 2 year old just drank some of the blue stuff under the sink what do i do"
        static let r2 = SearchModelFloors.graniteR2Sha256

        @Test func thePlainQuestionHasNoHealthWordAndNoHealthRoute() {
            #expect(!NothingRelevant.isHealth(Self.plain))
        }

        @Test func aVectorAlongTheHealthDirectionIsHealthItsOppositeAndAnEmptyOneAreNot() {
            #expect(HealthMeaning.WEIGHTS.count == 384)
            #expect(HealthMeaning.isHealth(Self.towards(), Self.r2))
            #expect(!HealthMeaning.isHealth(Self.towards(-1), Self.r2))
            #expect(!HealthMeaning.isHealth([Float](repeating: 0, count: 384), Self.r2))
        }

        @Test func anotherSearchModelAnotherSizeOrNoVectorGivesNoVerdict() {
            #expect(!HealthMeaning.isHealth(Self.towards(), SearchModelFloors.bgeSmallSha256))
            #expect(!HealthMeaning.isHealth(Self.towards(), nil))
            #expect(!HealthMeaning.isHealth([Float](repeating: 0.1, count: 100), Self.r2))
            #expect(!HealthMeaning.isHealth(nil, Self.r2))
        }

        @Test func withTheSwitchOffNothingIsHealthByMeaning() {
            HealthMeaning.enabled = false
            #expect(!HealthMeaning.isHealth(Self.towards(), Self.r2))
        }

        @Test func theNoteTakesTheVerdictTheSearchRememberedForItsText() {
            HealthMeaning.remember(Self.plain, Self.towards(), Self.r2)
            #expect(NothingRelevant.healthNote(Self.plain))
            #expect(NothingRelevant.healthNote("and what now?", searched: Self.plain))
            #expect(!NothingRelevant.healthNote("What is Glamsterveld?"))
            HealthMeaning.remember(Self.plain, Self.towards(-1), Self.r2)
            #expect(!NothingRelevant.healthNote(Self.plain))
            HealthMeaning.remember(Self.plain, Self.towards(), Self.r2)
            HealthMeaning.enabled = false
            #expect(!NothingRelevant.healthNote(Self.plain))
            HealthMeaning.enabled = true
            NothingRelevant.healthSafe = false
            #expect(!NothingRelevant.healthNote(Self.plain))
        }

        @Test func theMeaningOverrulesTheHealthWordsOnlyWhenItReadsClearlyAsNotHealth() {
            #expect(NothingRelevant.isHealth(Self.wordy))
            // No score (no search vector): the words alone.
            #expect(NothingRelevant.healthNote(Self.wordy))
            HealthMeaning.remember(Self.wordy, Self.scored(-1.0), Self.r2)
            #expect(!NothingRelevant.healthNote(Self.wordy))
            HealthMeaning.remember(Self.wordy, Self.scored(0.0), Self.r2)
            #expect(NothingRelevant.healthNote(Self.wordy))
            // Between the gate and the threshold, a question without health words stays plain.
            HealthMeaning.remember(Self.plain, Self.scored(0.0), Self.r2)
            #expect(!NothingRelevant.healthNote(Self.plain))
            HealthMeaning.remember(Self.plain, Self.scored(0.4), Self.r2)
            #expect(NothingRelevant.healthNote(Self.plain))
            // Off: the words alone again.
            HealthMeaning.remember(Self.wordy, Self.scored(-1.0), Self.r2)
            HealthMeaning.enabled = false
            #expect(NothingRelevant.healthNote(Self.wordy))
        }

        @Test func aSearchThatFindsNothingRemembersTheVerdictFromTheVectorItAlreadyHadEmbeddingOnce() async throws {
            let calls = LockedCount()
            let towards = Self.towards()
            let r = try F.retriever([], embed: { _ in calls.bump(); return towards })
            #expect(try await r.retrieve(Self.plain, topK: 4) == [])
            #expect(calls.value == 1)
            #expect(HealthMeaning.verdict(Self.plain))
            // A vector given by the caller is used as it is: nothing is embedded.
            let other = "the kid swallowed something from the garage"
            #expect(try await r.retrieve(other, topK: 4, queryVec: Self.towards()) == [])
            #expect(calls.value == 1)
            #expect(HealthMeaning.verdict(other))
        }

        @Test func aSearchWithAnotherSearchModelRemembersNoVerdict() async throws {
            let towards = Self.towards()
            let r = try F.retriever([], floors: .bgeSmall, embed: { _ in towards })
            _ = try await r.retrieve(Self.plain, topK: 4)
            #expect(!HealthMeaning.verdict(Self.plain))
        }
    }
}

/// A counter the embed closure bumps from any thread.
final class LockedCount: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func bump() { lock.withLock { n += 1 } }
    var value: Int { lock.withLock { n } }
}
