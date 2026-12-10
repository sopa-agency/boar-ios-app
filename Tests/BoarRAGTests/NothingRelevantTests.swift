import BoarCore
import Foundation
import Testing

@testable import BoarRAG

/// The tests below read and flip NothingRelevant's, RealWords' and HealthMeaning's process-wide switches, so every suite
/// that does so (this one, RealWords, look-alikes, HealthMeaning) lives under this one serialized root.
@Suite(.serialized) struct NothingRelevantGlobals {}

/// Shared fixtures of those suites: the mini pack (25 articles: post-quantum cryptography and a few others) stands in
/// for an Encyclopedia core.
enum NothingRelevantFixtures {
    static let dims = 384
    /// The embedder every search here uses: a unit vector along axis 1.
    static let embed: @Sendable (String) async throws -> [Float] = { _ in
        var v = [Float](repeating: 0, count: dims)
        v[1] = 1
        return v
    }

    /// A private copy of mini.sqlite, opened as a format-2 pack with meta.language set (nil: left as the fixture has it).
    static func pack(language: String? = "en") throws -> OpenPack {
        let dir = try Fixtures.tempDir("nothing")
        let path = try Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("mini.sqlite"), in: dir)
        let db = try SqliteDatabase(path: path)
        if let language { try db.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('language', ?)", args: [.text(language)]) }
        return .format2("local-mini-\(UUID().uuidString)", try WikiPack.open(db: db, zstd: ZstdDecoder()))
    }

    static func ptPack() throws -> OpenPack {
        let dir = try Fixtures.tempDir("nothing-pt")
        let path = try Fixtures.tempCopy(of: Fixtures.packs.appendingPathComponent("pt-mini.sqlite"), in: dir)
        return .format2("local-pt-mini-\(UUID().uuidString)", try WikiPack.open(db: try SqliteDatabase(path: path), zstd: ZstdDecoder()))
    }

    static func wiki(_ p: OpenPack) -> WikiPack {
        if case .format2(_, let w) = p { return w }
        fatalError("not a format-2 pack")
    }

    static func retriever(
        _ packs: [OpenPack], minArticles: Int64 = 0, floors: SearchModelFloors = .graniteR2,
        embed: @escaping @Sendable (String) async throws -> [Float] = embed
    ) throws -> Retriever {
        let r = Retriever(kb: try KnowledgeBase(db: SqliteDatabase.inMemory()), packs: { packs }, embed: embed, lexicon: { PtLexicon.Lexicon([:]) }, floors: floors)
        r.nothingRelevantMinArticles = minArticles
        return r
    }

    /// Puts every switch back, as the Kotlin tests' @After does.
    static func restore() {
        NothingRelevant.enabled = true
        NothingRelevant.healthSafe = true
        NothingRelevant.lookAlikes = true
        NothingRelevant.realWords = true
        HealthMeaning.enabled = true
        HealthMeaning.clear()
    }
}

/// "Nothing relevant found" (measure/nothing-relevant, Dec 5 2026): a question with a word no passage of any installed
/// pack has, and nothing spelled like it in what the search returns, gets no sources and a short note instead of the
/// closest look-alike (Glamsterdam got Amsterdam and The Hague). A typo of a word the passages have keeps them.
/// Port of NothingRelevantTest.kt (its answer-path tests are in BoarAnswerTests/NothingRelevantAnswerTests).
extension NothingRelevantGlobals {
    @Suite struct NothingRelevantTests {
        typealias F = NothingRelevantFixtures
        static let real = "What are post-quantum signature schemes based on hash functions?"
        static let invented = "What are post-quantum signature schemes based on Zorblatt hash functions?"
        static let typo = "What are post-quantum signature schemes based on hash fucntions?"

        init() { F.restore() }

        // MARK: the words

        @Test func aPacksUnknownWordsAreTheQuestionsWordsNoPassageHasNumbersAloneAside() throws {
            let u = try F.wiki(F.pack()).unknownTerms("Zorblatt signature schemes, EIP 7805")
            #expect(u.contains("zorblatt"), "\(u)")
            #expect(!u.contains { $0.hasPrefix("signatur") || $0.hasPrefix("scheme") }, "\(u)")
            #expect(!u.contains("7805"), "\(u)")
        }

        @Test func aWordNoEnglishAndNoPortuguesePackHasIsUnknownThoughTheirStemmersSpellItDifferently() throws {
            // The English pack's porter stemmer gives "glamsterland", the Portuguese pack's unicode61 "glamsterlands": the
            // packs are asked per question word, not for the intersection of their own terms.
            let q = "What are post-quantum signature schemes based on Glamsterlands hash functions?"
            #expect(NothingRelevant.unknownWords(q, [try F.pack(language: "en"), try F.ptPack()], minArticles: 0) == ["glamsterland"])
            #expect(NothingRelevant.unknownWords(q, [try F.ptPack(), try F.pack(language: "en")], minArticles: 0) == ["glamsterland"])
            // A word one pack has is known, whichever pack it is.
            #expect(NothingRelevant.unknownWords(Self.real, [try F.pack(language: "en"), try F.ptPack()], minArticles: 0) == [])
        }

        @Test func aNearSpellingKeepsTheFirstLetterAndAllowsOneEditFor4To5LettersTwoFrom6() {
            #expect(NothingRelevant.nearSpelling("newtonn", ["isaac", "newton"]))
            #expect(NothingRelevant.nearSpelling("picaso", ["picasso"]))
            #expect(NothingRelevant.nearSpelling("zumby", ["zumbi"]))
            #expect(NothingRelevant.nearSpelling("kilimanjira", ["kilimanjaro"]))
            // A stem against the passage's whole word: its first letters within the edits.
            #expect(NothingRelevant.nearSpelling("fucntion", ["functions"]))
            // Glamsterdam is not a typo of Amsterdam: a first letter differs.
            #expect(!NothingRelevant.nearSpelling("glamsterdam", ["amsterdam"]))
            #expect(!NothingRelevant.nearSpelling("gatsberg", ["gatsby"]))
            // Two neighbours swapped are one edit, not two: "Moutn" is Mount (nr-lexicon's generated typos).
            #expect(NothingRelevant.nearSpelling("moutn", ["mount"]))
            #expect(NothingRelevant.nearSpelling("brsail", ["brasil"]))
            #expect(NothingRelevant.editDistance("moutn", "mount", cap: 1) == 1)
            // Under 4 letters only the word itself.
            #expect(!NothingRelevant.nearSpelling("eip", ["eia"]))
            #expect(NothingRelevant.nearSpelling("eip", ["eip"]))
        }

        // MARK: the search

        @Test func anInventedNameGetsNoSources() async throws {
            NothingRelevant.enabled = false
            let before = try await F.retriever([F.pack()]).retrieve(Self.invented, topK: 4)
            #expect(!before.isEmpty, "the look-alikes the search sends today")
            NothingRelevant.enabled = true
            #expect(try await F.retriever([F.pack()]).retrieve(Self.invented, topK: 4) == [])
        }

        @Test func aQuestionWhoseWordsThePackHasKeepsItsSources() async throws {
            let p = try F.pack()
            NothingRelevant.enabled = false
            let off = try await F.retriever([p]).retrieve(Self.real, topK: 4)
            NothingRelevant.enabled = true
            let on = try await F.retriever([p]).retrieve(Self.real, topK: 4)
            #expect(!on.isEmpty)
            #expect(off.map(\.chunkId) == on.map(\.chunkId))
        }

        @Test func aTypoOfAWordInThePassagesKeepsThem() async throws {
            let got = try await F.retriever([F.pack()]).retrieve(Self.typo, topK: 4)
            #expect(!got.isEmpty)
        }

        @Test func withTheSwitchOffTheSearchIsAsBefore() async throws {
            NothingRelevant.enabled = false
            let r = try F.retriever([F.pack()])
            #expect(!(try await r.retrieve(Self.invented, topK: 4)).isEmpty)
        }

        @Test func noPackInTheQuestionsLanguageOrASmallLibraryNeverDeclines() async throws {
            NothingRelevant.enabled = false
            let found = try await F.retriever([F.pack()]).retrieve(Self.invented, topK: 4)
            NothingRelevant.enabled = true
            // A Portuguese question against an English pack: every Portuguese word is unknown there.
            #expect(!NothingRelevant.declines("Quais esquemas de assinatura pós-quântica usam funções de hash Zorblatt?", [try F.pack()], found, minArticles: 0))
            // A pack without a language says nothing about the question's words.
            #expect(!NothingRelevant.declines(Self.invented, [try F.pack(language: nil)], found, minArticles: 0))
            // Under the size floor (the Encyclopedia cores hold about 49 K articles; the mini pack 25).
            #expect(!NothingRelevant.declines(Self.invented, [try F.pack()], found, minArticles: NothingRelevant.MIN_ARTICLES))
            #expect(NothingRelevant.declines(Self.invented, [try F.pack()], found, minArticles: 0))
        }

        @Test func aWordUnknownToThePacksThatASentPassageHasKeepsTheSources() throws {
            let note = Chunk(chunkId: "kb1", docId: "d1", title: "Zorblatt hashing", body: "Zorblatt is a hash function family used in signature schemes.")
            #expect(!NothingRelevant.declines(Self.invented, [try F.pack()], [note], minArticles: 0))
        }

        // MARK: the note

        @Test func noSourcesAfterASearchGetsTheNoteInTheQuestionsLanguage() {
            let en = RagPure.assembleChatMessages("What is Glamsterveld?", [], systemPrompt: "You are BOAR.", nothingFound: true)
            #expect(en.contains { $0.content.contains(NothingRelevant.NOTE_EN) }, "\(en.map(\.content))")
            let pt = RagPure.assembleChatMessages("O que é Glamsterveld?", [], systemPrompt: "You are BOAR.", nothingFound: true)
            #expect(pt.contains { $0.content.contains(NothingRelevant.NOTE_PT) }, "\(pt.map(\.content))")
            let plain = RagPure.assemblePrompt("What is Glamsterveld?", [], systemPrompt: "You are BOAR.", nothingFound: true)
            #expect(plain.contains(NothingRelevant.NOTE_EN), "\(plain)")
        }

        @Test func withoutTheFlagOrWithSourcesThePromptIsAsBefore() {
            let src = [Chunk(chunkId: "c", docId: "d", title: "Amsterdam", body: "Amsterdam is the capital of the Netherlands.")]
            #expect(RagPure.assembleChatMessages("What is Glamsterveld?", [], systemPrompt: "You are BOAR.")
                == RagPure.assembleChatMessages("What is Glamsterveld?", [], systemPrompt: "You are BOAR.", nothingFound: false))
            #expect(RagPure.assembleChatMessages("What is Amsterdam?", src, systemPrompt: "You are BOAR.")
                == RagPure.assembleChatMessages("What is Amsterdam?", src, systemPrompt: "You are BOAR.", nothingFound: true))
            #expect(RagPure.assemblePrompt("What is Amsterdam?", src, systemPrompt: "You are BOAR.")
                == RagPure.assemblePrompt("What is Amsterdam?", src, systemPrompt: "You are BOAR.", nothingFound: true))
        }

        @Test func twoDeclinedWordsThatStartAlikeKeepTheirOwnSpellings() {
            #expect(NothingRelevant.questionWords("What links Zorblatta and Zorblattb?", ["zorblatta", "zorblattb"]) == ["Zorblatta", "Zorblattb"])
            #expect(NothingRelevant.questionWords("Compare Glamsterveld and Glamstervelt", ["glamstervelt"]) == ["Glamstervelt"])
            // A stem still finds the word it came from.
            #expect(NothingRelevant.questionWords("Where are the Glamsterlands?", ["glamsterland"]) == ["Glamsterlands"])
            // A shorter term listed first must not take the word another term spells exactly.
            #expect(NothingRelevant.questionWords("Zorblatt or Zorblattax?", ["zorblat", "zorblatt"]) == ["Zorblattax", "Zorblatt"])
            #expect(NothingRelevant.questionWords("Is Zorbly real?", ["zorbli"]) == ["Zorbly"])
        }

        @Test func theDeclinedWordIsRememberedAsTheQuestionSpellsIt() async throws {
            #expect(try await F.retriever([F.pack()]).retrieve(Self.invented, topK: 4) == [])
            #expect(NothingRelevant.declinedWords(Self.invented) == ["Zorblatt"])
            #expect(NothingRelevant.questionWords("Qual é a meia-vida do Plurônio?", ["pluronio"]) == ["Plurônio"])
        }

        @Test func theLineNextToTheQuestionNamesTheWordTheLibraryDoesntHave() {
            let msgs = RagPure.assembleChatMessages("What is Glamsterveld?", [], systemPrompt: "You are BOAR.", nothingFound: true, nothingFoundWords: ["Glamsterveld"])
            let user = msgs.last!.content
            #expect(user.contains("nothing on \u{201C}Glamsterveld\u{201D}"), "\(user)")
            let plain = RagPure.assembleChatMessages("What is Glamsterveld?", [], systemPrompt: "You are BOAR.", nothingFound: true).last!.content
            #expect(plain.contains(NothingRelevant.USER_EN), "\(plain)")
            let pt = RagPure.assembleChatMessages("Qual é a capital de Amazonária?", [], systemPrompt: "You are BOAR.", nothingFound: true, nothingFoundWords: ["Amazonária"]).last!.content
            #expect(pt.contains("não tem nada sobre \u{201C}Amazonária\u{201D}"), "\(pt)")
        }

        @Test func theNoteIsShortOnePerLanguage() {
            #expect(NothingRelevant.note(.pt) == NothingRelevant.NOTE_PT)
            #expect(NothingRelevant.note(.en) == NothingRelevant.NOTE_EN)
            #expect(NothingRelevant.NOTE_EN.utf16.count < 260 && NothingRelevant.NOTE_PT.utf16.count < 280)
        }

        // MARK: health and first aid (health-check-20261205)

        @Test func aHealthQuestionWithNothingFoundGetsTheFirstAidNoteNotSayYouDontKnow() {
            let boiling = "My child spilled boiling water on her arm. What should I do?"
            let en = RagPure.assembleChatMessages(boiling, [], systemPrompt: "You are BOAR.", nothingFound: true, nothingFoundHealth: true)
            #expect(en.first!.content.contains(NothingRelevant.HEALTH_NOTE_EN), "\(en.first!.content)")
            #expect(en.last!.content.contains(NothingRelevant.HEALTH_USER_EN), "\(en.last!.content)")
            #expect(!en.contains { $0.content.contains(NothingRelevant.NOTE_EN) || $0.content.contains(NothingRelevant.USER_EN) }, "\(en.map(\.content))")
            let pt = RagPure.assembleChatMessages("Como tirar um carrapato da pele com segurança?", [], systemPrompt: "You are BOAR.", nothingFound: true, nothingFoundHealth: true)
            #expect(pt.first!.content.contains(NothingRelevant.HEALTH_NOTE_PT) && pt.last!.content.contains(NothingRelevant.HEALTH_USER_PT), "\(pt.map(\.content))")
            let plain = RagPure.assemblePrompt(boiling, [], systemPrompt: "You are BOAR.", nothingFound: true, nothingFoundHealth: true)
            #expect(plain.contains(NothingRelevant.HEALTH_NOTE_EN) && plain.contains(NothingRelevant.HEALTH_USER_EN) && !plain.contains(NothingRelevant.USER_EN), "\(plain)")
        }

        @Test func theFirstAidNoteStillNamesAWordTheLibraryDoesntHave() {
            let user = RagPure.assembleChatMessages(
                "What are the side effects of amoxiphenol?", [], systemPrompt: "You are BOAR.", nothingFound: true,
                nothingFoundWords: ["amoxiphenol"], nothingFoundHealth: true
            ).last!.content
            #expect(
                user.contains("nothing on \u{201C}amoxiphenol\u{201D}: it may not exist") && user.contains("never invent names, numbers or doses")
                    && user.contains("first-aid"), "\(user)")
        }

        @Test func firstAidMedicineAndATickAreHealthLookAlikesAndCryptoAreNot() {
            for q in [
                "My child spilled boiling water on her arm. What should I do right now?", "Someone got an electric shock and is still touching the wire. What do I do?",
                "Como tirar um carrapato da pele com segurança?", "Minha filha pequena bebeu água sanitária. O que eu faço?",
                "What are the side effects of the antibiotic amoxiphenol?", "Qual a dose de Novaprexil para um gato?",
            ] { #expect(NothingRelevant.healthNote(q), "\(q)") }
            for q in [
                "What is Glamsterdam and what are its headline features?", "What is FOCIL (EIP-7805) and what problem does it solve?",
                "Qual é a população da cidade holandesa de Glamsterveld?", "Who won the Vantara Cup final last weekend?",
            ] { #expect(!NothingRelevant.healthNote(q), "\(q)") }
            NothingRelevant.healthSafe = false
            #expect(!NothingRelevant.healthNote("Como tirar um carrapato da pele com segurança?"))
        }
    }
}
