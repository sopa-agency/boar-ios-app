import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// NothingRelevant's real words (nr-lexicon, Dec 5 2026): a rare real word no pack has ("cozinhei", "hubby", "unclog")
/// isn't an unknown name, so it doesn't take the sources away. Measured on 75 answerable questions with such a word
/// (files/nr-lexicon-20261205): the shipped rule declined 70 of them, this 17, with the same held-out catches.
/// Port of RealWordsTest.kt.
extension NothingRelevantGlobals {
    @Suite struct RealWordsTests {
        typealias F = NothingRelevantFixtures

        init() { F.restore() }

        /// A pack that has exactly `words`.
        static func has(_ words: String...) -> ([String]) -> Bool { { c in c.contains { words.contains($0) } } }

        // MARK: Portuguese: an inflection of a word the pack has

        @Test func aPortugueseVerbFormCountsWhenThePackHasItsInfinitiveOrASiblingForm() {
            #expect(RealWords.known("cozinhei", "Cozinhei mandioca brava, ela tem cianeto?", "pt", Self.has("cozinhar")))
            #expect(RealWords.known("instalo", "Onde eu instalo um para-raios?", "pt", Self.has("instalado")))
            #expect(RealWords.known("viajaríamos", "Viajaríamos para Machu Picchu?", "pt", Self.has("viajar")))
            // gu and qu before e go back to g and c: refoguei is refogar, descasquei is descascar.
            #expect(RealWords.known("refoguei", "Refoguei alho e cebola", "pt", Self.has("refogar")))
            #expect(RealWords.known("descasquei", "Descasquei mandioca", "pt", Self.has("descascado")))
            // An infinitive the pack lacks, with a noun of it the pack has.
            #expect(RealWords.known("desparasitar", "Preciso desparasitar meu gato", "pt", Self.has("desparasitacao")))
        }

        @Test func aPortugueseDiminutiveOrPluralCountsWhenThePackHasTheWord() {
            #expect(RealWords.known("barriguinha", "dor na barriguinha", "pt", Self.has("barriga")))
            #expect(RealWords.known("cafezinhos", "Tomo três cafezinhos por dia", "pt", Self.has("cafe")))
            #expect(RealWords.known("filhotinho", "Meu filhotinho de gato", "pt", Self.has("filhote")))
            #expect(RealWords.known("tapiocas", "Vendo tapiocas na feira", "pt", Self.has("tapioca")))
            #expect(RealWords.known("composteira", "Coloquei minhocas na composteira", "pt", Self.has("composto")))
        }

        @Test func anEndingOnlyGoesBackToFormsOfItsOwnConjugationAndThePluperfectIsntRead() {
            // "Vantara" isn't vantar's pluperfect, and a bare -e isn't a form of an -ara word.
            #expect(!RealWords.known("vantara", "Quem ganhou a Copa Vantara?", "pt", Self.has("vante", "vanta", "vantar")))
            // Madagastar ends like an infinitive in -ar: madagaster (-er) is another verb, not its form.
            #expect(!RealWords.known("madagastar", "Qual é a capital de madagastar?", "pt", Self.has("madagaster")))
            // A form the rules do reach (portinaresca) is still a name when the question writes it as one.
            #expect(RealWords.known("portinaresco", "obras do pintor portinaresco", "pt", Self.has("portinaresca")))
            #expect(!RealWords.known("portinaresco", "Obras do pintor Teodoro Portinaresco", "pt", Self.has("portinaresca")))
        }

        // MARK: English

        @Test func anEnglishWordWithAPrefixOrAYCountsWhenThePackHasTheRest() {
            #expect(RealWords.known("unclog", "How do I unclog a toilet?", "en", Self.has("clog")))
            #expect(RealWords.known("reupholster", "I want to reupholster an armchair", "en", Self.has("upholster")))
            #expect(RealWords.known("underinflated", "What happens when tyres are underinflated?", "en", Self.has("inflated")))
            #expect(RealWords.known("mildewy", "Why do my towels smell mildewy?", "en", Self.has("mildew")))
        }

        @Test func anEnglishDictionaryWordCountsThoughNoPackHasIt() {
            #expect(RealWords.inEnglishList("hubby"))
            #expect(RealWords.inEnglishList("decaf"))
            #expect(!RealWords.inEnglishList("glamsterveld"))
            #expect(RealWords.known("hubby", "My hubby has gout", "en", Self.has()))
            #expect(RealWords.known("defog", "How do I defog my glasses?", "en", Self.has()))
        }

        @Test func chatWordsCountInBothLanguages() {
            #expect(RealWords.known("obg", "obg! e qual é a capital do Canadá?", "pt", Self.has()))
            #expect(RealWords.known("blz", "blz, e quem chegou ao Brasil em 1500?", "pt", Self.has()))
            #expect(RealWords.known("nope", "nope, I meant the tallest mountain in Africa", "en", Self.has()))
        }

        // MARK: names stay names

        @Test func aCapitalAfterAnOpeningQuoteStartsTheQuotedSentence() {
            #expect(!RealWords.nameLike("'Hubby has gout' - what should he do?", "hubby"))
            #expect(!RealWords.nameLike("She wrote \u{2018}Hubby has gout\u{2019}", "hubby"))
            #expect(!RealWords.nameLike("Ele disse \u{00AB}Marido tem gota\u{00BB}", "marido"))
            #expect(RealWords.nameLike("'My Hubby has gout'", "hubby"))
            #expect(RealWords.nameLike("Is O'Neill here?", "neill"))
        }

        @Test func aWordWrittenAsANameNeverCountsAsARealWord() {
            #expect(RealWords.nameLike("My Hubby has gout", "hubby"))
            #expect(!RealWords.nameLike("Hubby has gout", "hubby"))
            #expect(!RealWords.nameLike("My hubby has gout. Hubby is 50.", "hubby"))
            #expect(RealWords.nameLike("Install EIP7805 now", "eip7805"))
            #expect(RealWords.nameLike("What is the HomeHub?", "homehub"))
            #expect(!RealWords.known("hubby", "My Hubby has gout", "en", Self.has()))
            #expect(!RealWords.known("q8", "Qual é o preço do q8?", "pt", Self.has("q8")))
            #expect(!RealWords.known("glamsterveld", "what is the population of glamsterveld?", "en", Self.has()))
            #expect(!RealWords.known("zentrix", "o que é zentrix?", "pt", Self.has()))
        }

        @Test func theCandidateFormsAreFewAndLongEnough() {
            let c = RealWords.ptCandidates("cozinhei")
            #expect(c.contains("cozinhar"), "\(c)")
            #expect(c.count < 60 && c.allSatisfy { $0.utf16.count >= 3 }, "\(c)")
            #expect(Set(RealWords.enCandidates("unclog")) == ["clog"])
        }

        // MARK: in the search

        static let real = "What are post-quantum signature schemes based on hash functions?"

        @Test func aRareRealWordThePackLacksKeepsTheSources() async throws {
            let p = try F.pack()
            let q = "My hubby asks: what are post-quantum signature schemes based on hash functions?"
            // Porter makes it "hubbi".
            #expect(try F.wiki(p).unknownTerms(q).contains { $0.hasPrefix("hubb") }, "hubby is unknown to the mini pack")
            #expect(!(try await F.retriever([p]).retrieve(q, topK: 4)).isEmpty)
        }

        @Test func aPrefixedWordWhoseRestThePackHasKeepsTheSources() async throws {
            let p = try F.pack()
            let q = "What are post-quantum signature schemes based on rehashed functions?"
            #expect(try F.wiki(p).hasAnyWord(["hashed"]))
            #expect(!(try await F.retriever([p]).retrieve(q, topK: 4)).isEmpty)
        }

        @Test func theSameWordWrittenAsANameStillDeclines() async throws {
            let q = "What are post-quantum signature schemes based on Hubby hash functions?"
            #expect(try await F.retriever([F.pack()]).retrieve(q, topK: 4) == [])
            #expect(!(try await F.retriever([F.pack()]).retrieve(Self.real, topK: 4)).isEmpty)
        }

        @Test func aPackHasAWordWhenFTS5sTermForItIsInSomePassage() throws {
            let p = try F.wiki(F.pack())
            #expect(try p.hasAnyWord(["zzzqqq", "signatures"]))
            #expect(!(try p.hasAnyWord(["zzzqqq", "glamsterveld"])))
            #expect(!(try p.hasAnyWord([])))
        }
    }
}
