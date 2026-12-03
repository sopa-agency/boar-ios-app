import BoarRAG
import Testing

/// Each search model has its own similarity floors; bge-small's are today's, unchanged (SearchModelFloorsTest.kt).
@Suite struct SearchModelFloorsTests {
    @Test func bgeSmallKeepsTodaysFloors() {
        let f = SearchModelFloors.forModel(SearchModelFloors.bgeSmallSha256)
        #expect(f.minSemanticSimilarity == 0.55)
        #expect(f.answerMinSimilarity == 0.7)
        #expect(f.packSemanticKeep == 0.7)
        #expect(f.packMeaningFloor == nil)
        for m in RetrievalMode.allCases {
            let p = m.params().withModelFloors(f)
            var expected = m.params()
            expected.minSemanticFloor = 0.55; expected.answerMinFloor = 0.7
            #expect(p == expected)
            #expect(p.minSemanticSimilarity == m.params().minSemanticSimilarity)
            #expect(p.answerMinSimilarity == m.params().answerMinSimilarity)
        }
    }

    @Test func anUnknownSearchModelGetsBgeSmallsFloors() {
        #expect(SearchModelFloors.forModel(String(repeating: "0", count: 64)) == .bgeSmall)
        #expect(SearchModelFloors.forModel(nil) == .bgeSmall)
    }

    @Test func graniteR2HasItsOwnHigherFloors() throws {
        let f = SearchModelFloors.forModel(SearchModelFloors.graniteR2Sha256)
        #expect(f == .graniteR2)
        #expect(f.minSemanticSimilarity > 0.55 && f.answerMinSimilarity > 0.7 && f.packSemanticKeep > 0.7)
        let floor = try #require(f.packMeaningFloor)
        #expect(floor < f.packSemanticKeep)
        let p = RetrievalParams.default.withModelFloors(f)
        #expect(p.minSemanticSimilarity == f.minSemanticSimilarity)
        #expect(p.answerMinSimilarity == f.answerMinSimilarity)
    }

    @Test func floorsSetByHandAreKept() {
        let custom = RetrievalParams(minSemanticFloor: 0.6, answerMinFloor: 0.75)
        #expect(custom.withModelFloors(.graniteR2) == custom)
    }

    @Test func floorsSetByHandToBgeSmallsValuesAreKeptToo() {
        let custom = RetrievalParams(minSemanticFloor: RagPure.minSemanticSimilarity, answerMinFloor: RagPure.answerMinSimilarity)
        let p = custom.withModelFloors(.graniteR2)
        #expect(p.minSemanticSimilarity == RagPure.minSemanticSimilarity)
        #expect(p.answerMinSimilarity == RagPure.answerMinSimilarity)
    }

    @Test func withR2sFloorsAWeakPassageNoLongerReachesTheModel() {
        // A knowledge-base hit at 0.8: over bge's 0.7 gate, under r2's.
        let weak = Chunk(chunkId: "c", docId: "d", title: "T", body: "x", score: 0.8, matchType: .semantic, similarity: 0.8)
        let bge = RetrievalParams.default.withModelFloors(.bgeSmall)
        let r2 = RetrievalParams.default.withModelFloors(.graniteR2)
        #expect(RagPure.gateByRelevance([weak], minSimilarity: bge.answerMinSimilarity).map(\.chunkId) == ["c"])
        #expect(RagPure.gateByRelevance([weak], minSimilarity: r2.answerMinSimilarity).map(\.chunkId) == [])
    }
}
