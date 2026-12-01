import BoarCore
@testable import BoarRAG
import Foundation
import Testing

/// BOAR Simple's own guide and FAQ (BOAR-121): the app picks them instead of the full app's when it is the simple edition;
/// the engine only takes the texts it is given. They must describe what the simple edition has and name nothing it lacks.
@Suite struct BoarSimplePackTests {
    private static func asset(_ name: String) throws -> String {
        try String(contentsOf: Fixtures.root.appending(path: "App/Resources/Data/\(name)"), encoding: .utf8)
    }

    private let guides: [String: String]
    private let faq: String
    private let simple: [BoarPack.Passage]
    private let full: [BoarPack.Passage]

    init() throws {
        guides = ["en": try Self.asset("boar-simple-guide-en.md"), "pt": try Self.asset("boar-simple-guide-pt.md")]
        faq = try Self.asset("boar-simple-faq.json")
        simple = try BoarPack.passages(guides: guides, faqJson: faq)
        full = try BoarPack.passages(
            guides: ["en": try Self.asset("boar-guide-en.md"), "pt": try Self.asset("boar-guide-pt.md")], faqJson: try Self.asset("boar-faq.json")
        )
    }

    /// What the simple edition lacks (Edition.swift, the BOAR-121 card), EN and PT, as whole words.
    private static let forbidden = [
        "plugins?", "labs?", "boar labs", "press", "cards?", "canvas", "cohazard", "vitals", "designer", "nomad", "lunar", "guard",
        "deep research", "pesquisa profunda", "personal files", "local files", "arquivos locais", "knowledge packs?", "pacotes? de conhecimento",
        "knowledge", "conhecimento", "model catalog", "cat[áa]logo de modelos", "models screen", "profiles?", "perfis", "perfil", "starter", "explorer", "pro",
        "keep going", "answer styles?", "estilos? de resposta", "succinct", "thorough", "sucinto", "boarverse", "avatars?", "hugging face",
        "discover", "evaluation", "avalia[çc][ãa]o", "mac", "technical details", "detalhes t[ée]cnicos", "pin", "staged", "tiles", "max output tokens",
        "run setup again", "reset settings", "start over", "thumbs?", "positivo ou negativo",
    ]

    private func hits(_ text: String) -> [String] {
        Self.forbidden.filter { w in
            text.range(of: "(?<![\\p{L}\\p{N}_])\(w)(?![\\p{L}\\p{N}_])", options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    @Test func theSimpleGuideAndFaqNameNoFeatureTheSimpleEditionLacks() {
        for p in simple { #expect(hits(p.title + "\n" + p.body).isEmpty, "\(p.id): \(hits(p.title + "\n" + p.body))") }
        // The check bites: the full app's guide trips it.
        #expect(!hits(full.map(\.body).joined(separator: "\n")).isEmpty)
    }

    @Test func theSimpleGuideCoversWhatTheEditionHasInBothLanguages() {
        func has(_ lang: String, _ title: String) -> Bool { simple.contains { $0.lang == lang && $0.id.contains("-guide-") && $0.title.hasSuffix(title) } }
        for t in ["Working offline", "Sources above an answer", "Instant answers", "Lock", "Appearance", "Erase everything", "Privacy", "Voice input", "About BOAR"] {
            #expect(has("en", t), "\(t)")
        }
        for t in ["Funcionando offline", "Fontes acima da resposta", "Respostas instantâneas", "Bloqueio", "Aparência", "Apagar tudo", "Privacidade", "Entrada por voz", "Sobre o BOAR"] {
            #expect(has("pt", t), "\(t)")
        }
        let tools = simple.first { $0.lang == "en" && $0.title.hasSuffix("Instant answers") }!.body
        for t in ["Calculator", "Distance", "Facts", "Carbon monoxide"] { #expect(tools.contains(t), "\(t)") }
        let toolsPt = simple.first { $0.lang == "pt" && $0.title.hasSuffix("Respostas instantâneas") }!.body
        for t in ["Calculadora", "Distância", "Fatos", "monóxido de carbono"] { #expect(toolsPt.contains(t), "\(t)") }
        #expect(simple.filter { $0.id.contains("-faq-") }.allSatisfy { $0.source.hasPrefix("BOAR FAQ,") || $0.source.hasPrefix("FAQ do BOAR,") })
        #expect(simple.allSatisfy { BoarPack.langOf($0.id) == $0.lang && $0.body.u16Count <= BoarPack.maxChars + 400 })
        #expect(simple.count == Set(simple.map(\.id)).count)
        #expect(simple.allSatisfy { BoarPack.isBoarSource($0.source) })
    }

    /// An install that had the full app's passages (or an older simple text) ends with exactly the simple ones.
    @Test func syncingTheSimplePackReplacesAnotherEditionsPassages() async throws {
        let kb = try KnowledgeBase(db: SqliteDatabase.inMemory())
        let vocab = Vocab()
        _ = try await kb.syncBoar(full) { vocab.vec($0) }
        let n = try await kb.syncBoar(simple) { vocab.vec($0) }
        // Text both editions share (the same id, a hash of it) stays; the rest is swapped.
        #expect(n == simple.count - Set(full.map(\.id)).intersection(simple.map(\.id)).count)
        #expect(try kb.chunkCount() == simple.count)
        #expect(try await kb.syncBoar(simple) { vocab.vec($0) } == 0)
    }

    @Test func selfQuestionsReachTheGuideOnlyWhenTheAppAsksForIt() {
        let asks = [
            "what can you do?", "What can you do for me", "how do I change the model?", "how can I switch the model", "what are plugins?",
            "how do I add my files?", "Can I upload my documents?", "o que você sabe fazer?", "o que voce pode fazer", "como eu troco o modelo?",
            "o que são plugins?", "como adicionar meus arquivos?", "onde ficam as configurações?",
        ]
        for q in asks {
            #expect(BoarPack.aboutBoar(q, selfQuestions: true), "\(q)")
        }
        for q in ["What are the models of the atom?", "How do wild pigs live?", "How do I change a tire?", "Who wrote the file format spec?"] {
            #expect(!BoarPack.aboutBoar(q, selfQuestions: true), "\(q)")
        }
        // Only the whole question counts: the same words inside a health or everyday question go to the library (review of #73).
        let notAboutTheApp = [
            "What do you do if you get stung by a bee?", "What can you do for a sprained ankle?", "o que você pode fazer em caso de queimadura?",
            "o que você pode fazer se engolir algo errado?", "camera settings for night photos", "what are hair extensions?",
            "how to recover my files after a crash", "how to read the notes on a guitar", "how to select a model in linear regression",
            "baixar modelo de procuração", "como escolher um modelo de currículo", "mudança de modelo econômico",
        ]
        for q in notAboutTheApp {
            #expect(!BoarPack.aboutBoar(q, selfQuestions: true), "\(q)")
        }
        #expect(BoarPack.aboutBoar("como eu baixo outros modelos?", selfQuestions: true))
        // Off by default: the full app and the Mac app route as before.
        for q in asks where !BoarPack.aboutBoar(q) { #expect(!BoarPack.aboutBoar(q, selfQuestions: false), "\(q)") }
        #expect(!BoarPack.aboutBoar("what are plugins?") && !BoarPack.aboutBoar("how do I change the model?"))
    }

    /// Retrieval end to end over the simple pack: each question brings the guide's own passage, never a full-app one.
    @Test func eachSelfQuestionRetrievesTheSimpleGuideNotTheFullOne() async throws {
        let kb = try KnowledgeBase(db: SqliteDatabase.inMemory())
        let vocab = Vocab()
        _ = try await kb.syncBoar(simple) { vocab.vec($0) }
        // A stand-in for the search model that understands each question: it embeds it as the passage that answers it.
        let answers = Dictionary(uniqueKeysWithValues: Self.cases.map { q, title in
            (q, simple.first { $0.title.hasSuffix(title) }.map { "\($0.title)\n\($0.body)" } ?? q)
        })
        let embed: @Sendable (String) async throws -> [Float] = { vocab.vec(answers[$0] ?? $0) }
        let r = Retriever(kb: kb, packs: { [] }, embed: embed, lexicon: { PtLexicon.Lexicon([:]) }, selfQuestions: true)
        let plain = Retriever(kb: kb, packs: { [] }, embed: embed, lexicon: { PtLexicon.Lexicon([:]) })
        for (q, title) in Self.cases {
            let found = try await r.retrieve(q, topK: 4)
            #expect(found.contains { $0.title.hasSuffix(title) } || found.contains { $0.title.contains(title) }, "\(q) -> \(found.map(\.title))")
            #expect(found.allSatisfy { hits($0.title + "\n" + $0.body).isEmpty }, "\(q)")
        }
        // Without the option "what are plugins?" is not a question about BOAR: nothing from BOAR's pack comes back.
        #expect(try await plain.retrieve("what are plugins?", topK: 4).allSatisfy { !$0.chunkId.hasPrefix(BoarPack.prefix) })
    }

    private static let cases: [(String, String)] = [
            ("what can you do?", "What BOAR can do"),
            ("how do I change the model?", "Changing how BOAR works"),
            ("what are plugins?", "Instant answers"),
            ("how do I add my files?", "Changing how BOAR works"),
            ("o que você sabe fazer?", "O que o BOAR sabe fazer"),
            ("does BOAR work offline?", "Working offline"),
            ("how do I lock BOAR?", "Lock"),
        ]

    /// The app picks the simple texts behind `Edition.isSimple` and keeps loading the full ones otherwise.
    @Test func theAppLoadsTheSimpleTextsOnlyForTheSimpleEdition() throws {
        let services = try String(contentsOf: Fixtures.root.appending(path: "App/Sources/Services/BoarServices.swift"), encoding: .utf8)
        #expect(services.contains(#"Edition.isSimple ? "boar-simple-guide-" : "boar-guide-""#))
        #expect(services.contains(#"Edition.isSimple ? "boar-simple-faq" : "boar-faq""#))
        #expect(services.contains("selfQuestions: Edition.isSimple"))
    }

    private final class Vocab: @unchecked Sendable {
        var words: [String: Int] = [:]
        static let letters = try! NSRegularExpression(pattern: "\\p{L}+")
        func vec(_ t: String) -> [Float] {
            var v = [Float](repeating: 0, count: 4096)
            let s = t.lowercased()
            for m in Self.letters.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
                let w = String(s[Range(m.range, in: s)!])
                if words[w] == nil { words[w] = words.count % 4096 }
                v[words[w]!] += 1
            }
            let n = v.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot()
            return n > 0 ? v.map { $0 / n } : v
        }
    }
}
