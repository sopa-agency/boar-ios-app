import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// Look-alikes (nr-lexicon, Dec 5 2026, adam: "take the +6"): a word a passage spells within the typo tolerance keeps the
/// sources only when the edits are ones people make - a dropped or doubled letter, two neighbours swapped, a vowel for a
/// vowel, an extra vowel or h, a phonetic pair (c/k, s/z, i/y, x/ch...), a key next to the right one. Madagastar (t for c),
/// Amazonaria (an extra "ar"), Tordesilhanas (an extra "na") aren't typos of the real names. Port of LookAlikeTest.kt.
extension NothingRelevantGlobals {
    @Suite struct LookAlikeTests {
        typealias F = NothingRelevantFixtures

        init() { F.restore() }

        private func near(_ t: String, _ w: String...) -> Bool { NothingRelevant.nearSpelling(t, Set(w)) }

        @Test func aLookAlikeOneUnlikelyEditFromARealNameIsNotATypoOfIt() {
            #expect(!near("madagastar", "madagascar"))
            #expect(!near("amazonaria", "amazonia"))
            #expect(!near("tordesilhanas", "tordesilhas"))
            #expect(!near("austerwitz", "austerlitz"))
        }

        @Test func typosPeopleMakeStillKeepTheSources() {
            #expect(near("newtonn", "newton"))  // a doubled letter
            #expect(near("picaso", "picasso"))  // a dropped letter
            #expect(near("moutn", "mount"))  // two neighbours swapped
            #expect(near("conselhero", "conselheiro"))
            #expect(near("zumby", "zumbi"))  // i and y
            #expect(near("garrinxa", "garrincha"))  // x for ch
            #expect(near("pedru", "pedro"))  // a vowel for a vowel
            #expect(near("noronya", "noronha"))
            #expect(near("portugsl", "portugal"))  // the key next to it
            #expect(near("liteeatur", "literature"))  // a stem against the passage word's start
        }

        @Test func lookAlikesThatChangeOnlyVowelsAreStillTakenForTypos() {
            #expect(near("kilimanjira", "kilimanjaro"))
            #expect(near("lesothia", "lesotho"))
            #expect(near("albertia", "alberta"))
        }

        @Test func theHumanEditDistanceCountsOnlyTheEditsPeopleMake() {
            #expect(NothingRelevant.humanDistance("madagasar", "madagascar", cap: 2) == 1)
            #expect(NothingRelevant.humanDistance("madagastar", "madagascar", cap: 2) > 2)
            #expect(NothingRelevant.humanDistance("pluronium", "plutonium", cap: 2) == 1)  // r and t are neighbours
            #expect(NothingRelevant.humanDistance("newton", "newton", cap: 2) == 0)
        }

        @Test func withTheSwitchOffAnyNearSpellingIsATypoAsFirstShipped() {
            NothingRelevant.lookAlikes = false
            #expect(near("madagastar", "madagascar"))
            #expect(near("tordesilhanas", "tordesilhas"))
        }

        @Test func inTheSearchALookAlikeOfAPassageWordGetsNoSourcesARealTypoKeepsThem() async throws {
            let lookAlike = "What are post-quantum signature schemes based on hash functiors?"
            NothingRelevant.lookAlikes = false
            #expect(!(try await F.retriever([F.pack()]).retrieve(lookAlike, topK: 4)).isEmpty)
            NothingRelevant.lookAlikes = true
            #expect(try await F.retriever([F.pack()]).retrieve(lookAlike, topK: 4) == [])
            #expect(!(try await F.retriever([F.pack()]).retrieve("What are post-quantum signature schemes based on hash fucntions?", topK: 4)).isEmpty)
        }
    }
}
