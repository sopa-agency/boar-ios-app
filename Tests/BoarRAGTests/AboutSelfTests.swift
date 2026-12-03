import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// A question to BOAR about itself reads the BOAR Guide, not Wikipedia, and "What BOAR is" and "Plugins" are always among
/// its sources (android AboutSelfTest, 6b296ec6, 0e8afbaa).
@Suite struct AboutSelfTests {
    @Test func questionsToBoarAboutItselfAreAboutBoarInEnglishAndPortuguese() {
        for q in [
            "Who are you?", "What are you?", "What can you do?", "How can you help me?", "How do you work?", "Are you an AI?", "Are you offline?",
            "What is your name?", "Can you draw?", "Can you make PDFs?", "How do I turn on plugins?", "How do I turn on plugins in BOAR?",
            "Quem é você?", "O que você é?", "O que você pode fazer?", "Como você funciona?", "Você é uma IA?", "Qual é o seu nome?",
            "Você desenha?", "Você consegue desenhar?", "Como ligo os plugins?",
        ] { #expect(BoarPack.aboutBoar(q), "\(q)") }
    }

    /// The first-aid and everyday look-alikes stay with the library (Android's rule matches none of them: it takes the whole
    /// message, not a phrase inside a question).
    @Test func lookAlikesStayOrdinaryQuestions() {
        for q in [
            "Who are you, Mozi?", "Who Are You (album)", "What can you do about a nosebleed?", "Who are you voting for in the poem?",
            "How do I turn on plugins in WordPress?", "How do I enable plugins in Chrome?",
            "what do you do if you get stung by a bee?", "What can you do for a burn?", "what can you do to stop a nosebleed",
            "how to select a model in linear regression", "baixar modelo de procuração", "O que você faz se for picado por uma abelha?",
        ] {
            #expect(!BoarPack.aboutBoar(q), "\(q)")
            #expect(!BoarPack.searchesAnyway(q), "\(q)")
        }
    }

    private func c(_ title: String, _ sim: Double, _ lang: String = "en") -> Chunk {
        Chunk(chunkId: "\(BoarPack.prefix)\(lang)-guide-x-\(title.hashValue)", docId: "d", title: title, body: "body", similarity: sim)
    }

    @Test func aSelfQuestionGetsWhatBoarIsAndPluginsFirstThenTheSearchsBest() {
        let hits = [c("BOAR Guide · Answer styles", 0.8), c("BOAR Guide · Plugins", 0.6), c("BOAR Guide · What BOAR is", 0.58),
                    c("BOAR Guide · Privacy", 0.7), c("Guia do BOAR · O que é o BOAR", 0.9, "pt")]
        #expect(BoarPack.forSelfQuestion(hits, lang: "en", max: 3).map(\.title)
            == ["BOAR Guide · What BOAR is", "BOAR Guide · Plugins", "BOAR Guide · Answer styles"])
        // "Can you draw?" missed Designer, named in "The plugins" (its later part too).
        let more = hits + [c("BOAR Guide · The plugins", 0.5), c("BOAR Guide · The plugins (2)", 0.4)]
        #expect(BoarPack.forSelfQuestion(more, lang: "en", max: 5).map(\.title) == [
            "BOAR Guide · What BOAR is", "BOAR Guide · The plugins", "BOAR Guide · The plugins (2)", "BOAR Guide · Plugins", "BOAR Guide · Answer styles",
        ])
        #expect(BoarPack.forSelfQuestion(hits, lang: "pt", max: 3).first?.title == "Guia do BOAR · O que é o BOAR")
    }

    @Test func aSelfQuestionSearchesEvenWhenItsTaskTypeWouldSkipTheSearch() {
        #expect(BoarPack.searchesAnyway("Who are you?") && BoarPack.searchesAnyway("What can you do?"))
        #expect(!BoarPack.searchesAnyway("hello"))
    }

    @Test func theAdvancedSettingsAndDeviceSetupNamesAreAboutBoar() {
        for q in ["Where are the advanced settings?", "O que é Ajustes do aparelho?"] { #expect(BoarPack.aboutBoar(q), "\(q)") }
    }
}
