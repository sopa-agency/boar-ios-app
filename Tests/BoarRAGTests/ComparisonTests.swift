import Testing

@testable import BoarRAG

/// A comparison gets both sides (adam, X6, Dec 3): "Brasil e Rússia comparados: população, área e economia" read only
/// Russia, both quotes from it. The Portuguese names pass dropped "Brasil" (a short word opening the question isn't
/// "specific"), and compression cut the Brazil article, whose English sentences share no word with the question
/// (android ComparisonTest).
@Suite struct ComparisonTests {
    private var lexicon: PtLexicon.Lexicon { RagTextGoldenTests.lexicon }

    private func expectSides(_ a: String, _ b: String, _ q: String) {
        let s = Comparison.sides(q)
        #expect(s?.0 == a && s?.1 == b, "sides(\(q)) = \(String(describing: s))")
    }

    @Test func findsBothSidesOfEnglishComparisons() {
        expectSides("Privacy Pools", "Tornado Cash", "What is the difference between Privacy Pools and Tornado Cash?")
        expectSides("Brazil", "Russia", "Does Brazil have more people than Russia?")
        expectSides("Brazil", "Russia", "Compare Brazil and Russia: population, area and economy")
        expectSides("polar bear", "grizzly bear", "Is a polar bear bigger than a grizzly bear?")
        expectSides("Canada", "China", "Which is bigger, Canada or China?")
        expectSides("Bitcoin", "Ethereum", "Bitcoin vs Ethereum")
    }

    @Test func findsBothSidesOfPortugueseComparisons() {
        expectSides("Brasil", "Rússia", "Brasil e Rússia comparados: população, área e economia")
        expectSides("Brasil", "Rússia", "Compare o Brasil e a Rússia")
        expectSides("leão", "tigre", "Qual a diferença entre o leão e o tigre?")
        expectSides("Canadá", "China", "Qual é maior, Canadá ou China?")
        expectSides("Brasil", "Rússia", "O Brasil tem mais habitantes que a Rússia?")
        expectSides("Japão", "Alemanha", "Japão vs Alemanha")
    }

    @Test func leavesOtherQuestionsAlone() {
        #expect(Comparison.sides("Which countries are bigger than India by area?") == nil)
        #expect(Comparison.sides("How far is it to walk from Paris to Rome and back?") == nil)
        #expect(Comparison.sides("O que é a fotossíntese?") == nil)
        #expect(Comparison.sides("Quais países são maiores que a Índia?") == nil)
        #expect(Comparison.sides("Compare") == nil)
    }

    @Test func eachPortugueseSideGetsItsEnglishNameTheShortOpeningWordToo() {
        #expect(Comparison.englishSideNames("Brasil e Rússia comparados: população, área e economia", lexicon) == ["Brazil", "Russia"])
        #expect(Comparison.englishSideNames("Qual a diferença entre o leão e o tigre?", lexicon) == ["Lion", "Tiger"])
        #expect(Comparison.englishSideNames("O que é a fotossíntese?", lexicon) == [])
    }

    private func chunk(_ id: String, _ title: String, _ body: String) -> Chunk { Chunk(chunkId: id, docId: "doc:\(title)", title: title, body: body) }

    @Test func compressionKeepsBothSidesOfAComparisonTheOneSharingNoWordWithTheQuestionToo() {
        let q = "Brasil e Rússia comparados: população, área e economia"
        let found = [
            chunk("r1", "Russia", "Russia is the largest country in the world by area. Its population is about 146 million. The economy of Russia is a mixed economy."),
            chunk("b1", "Brazil", "Brazil is the largest country in South America. It is the fifth-largest country by area and the seventh-largest by population."),
            chunk("r2", "Russia", "Russia has a high-income economy. Its area is 17 million square kilometres."),
        ]
        let kept = Compress.forAnswer(q, found, taskType: "compare").chunks.map(\.title)
        #expect(kept.contains("Brazil") && kept.contains("Russia"), "both sides kept: \(kept)")
    }

    @Test func compressionOfOtherQuestionsIsUnchanged() {
        let q = "Qual a população da Rússia?"
        let found = [
            chunk("r1", "Russia", "Russia has a population of about 146 million."),
            chunk("b1", "Brazil", "Brazil is the largest country in South America."),
        ]
        #expect(Compress.compress(q, found, tokenBudget: Compress.fastLookupTokens) == Compress.forAnswer(q, found, taskType: "lookup"))
    }
}
