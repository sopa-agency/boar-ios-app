import BoarRAG
import Testing

/// android X6, 30 Nov ("pt search fix"): "Compare a Revolução Francesa e a Revolução Industrial." found no sources: search
/// read it as English and never looked up the English names (French Revolution, Industrial Revolution). PtSearchGateTest.kt.
struct PtSearchGateTests {
    @Test func aPortugueseComparisonSearchesWithTheEnglishNamesItMentions() {
        let q = "Compare a Revolução Francesa e a Revolução Industrial."
        #expect(RagPure.searchesInPortuguese(q))
        #expect(Set(PtLexicon.englishNamesIn(q, RagTextGoldenTests.lexicon)) == ["French Revolution", "Industrial Revolution"])
    }

    @Test func anEnglishQuestionNamingAPortuguesePlaceStillSearchesInEnglish() {
        #expect(!RagPure.searchesInPortuguese("What happened in São Paulo in 1932?"))
        #expect(!RagPure.searchesInPortuguese("Who influenced Camões?"))
    }
}
