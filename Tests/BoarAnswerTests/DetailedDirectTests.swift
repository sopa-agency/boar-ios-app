import BoarCore
import BoarRAG
import Foundation
import Testing

@testable import BoarAnswer

/// Arm D as Detailed's default (adam, 1 Dec; desktop benchmark: never worse than the staged Detailed, half the words and
/// time, fewer confidently wrong answers): the Detailed prompt's first rule and reminder, and one generation per answer
/// (android DetailedDirectTest).
struct DetailedDirectTests {
    private let p = try! Personalities.bundled()
    private let firstRule = "Start with a direct answer in 1–2 sentences, then only the detail the sources support, at most 150 words. Stop when the sources run out."
    private let reminder = "Direct answer first. Only what the sources support, at most 150 words."
    private let doWhatAsked = "Always do what the user asks: write code, give examples, make tables, and calculate from numbers given in the question."

    @Test func detailedsFirstRuleIsTheDirectAnswerWithAtMost150WordsForEveryModel() {
        for small in [false, true] {
            let (prompt, styleReminder) = p.promptFor("detailed", customPrompt: nil, smallModel: small)
            let lines = prompt.components(separatedBy: "\n")
            #expect(lines[0] == "You are Boar, an offline research assistant on this phone.")
            #expect(lines[1] == firstRule)
            #expect(styleReminder == reminder)
            #expect(!prompt.contains("100–200"))
            // The other rules are kept.
            #expect(prompt.contains("\n- Use the sources below. Quote numbers, names, dates and technical terms exactly as the sources write them."))
            #expect(prompt.contains("\n- Cite each source you use by its number, like [1]."))
        }
    }

    @Test func theBigModelKeepsItsDoWhatTheUserAsksLineAsItWasTheSmallOneDoesntHaveIt() {
        let big = p.promptFor("detailed", customPrompt: nil, smallModel: false).systemPrompt
        let small = p.promptFor("detailed", customPrompt: nil, smallModel: true).systemPrompt
        #expect(big.components(separatedBy: "\n").last == doWhatAsked)
        #expect(small + "\n" + doWhatAsked == big)
    }

    @Test func thePortugueseTableHasTheNewDetailedTexts() throws {
        for small in [false, true] {
            let (prompt, styleReminder) = p.promptFor("detailed", customPrompt: nil, smallModel: small)
            let pt = try #require(StylePt.of(prompt))
            #expect(pt != prompt)
            #expect(pt.components(separatedBy: "\n")[1].contains("no máximo 150 palavras"))
            #expect(StylePt.of(styleReminder) == "Resposta direta primeiro. Só o que as fontes sustentam, em no máximo 150 palavras.")
        }
        #expect(try #require(StylePt.of(p.promptFor("detailed", customPrompt: nil).systemPrompt))
            .hasSuffix("Sempre faça o que o usuário pede: escreva código, dê exemplos, monte tabelas e calcule a partir dos números dados na pergunta."))
    }

    private final class Model: TextModelSession, @unchecked Sendable {
        let info = ModelInfo(name: "fake.gguf", backend: "test")
        let capabilities = ModelCapabilities(hasChatTemplate: false, acceptsRawPrompt: true)
        private let reply: String
        let requests = Log<GenerationRequest>()
        init(_ reply: String) { self.reply = reply }
        var prompts: [String] { requests.all.map { if case .prompt(let p) = $0.input { p } else { "" } } }
        var budgets: [Int] { requests.all.map(\.sampling.nPredict) }
        func cancel() {}
        func close() async {}
        func generate(_ request: GenerationRequest) -> AsyncThrowingStream<GenerationEvent, Error> {
            requests.add(request)
            let reply = reply
            return AsyncThrowingStream { c in
                c.yield(.piece(reply))
                c.finish()
            }
        }
    }

    private static let volcano = Chunk(chunkId: "v1", docId: "volcano", title: "Volcano", body: "A volcano forms where magma rises through the crust. Mount Etna is 3,357 m high.")
    private func staged() -> StagedAnswer { StagedAnswer(retrieve: { _, _ in [Self.volcano] }, classify: { _ in "explanation" }, retrievalIrrelevant: { _ in false }) }
    private func collect(_ s: AsyncThrowingStream<StagedEvent, Error>) async throws -> [StagedEvent] {
        var out: [StagedEvent] = []
        for try await e in s { out.append(e) }
        return out
    }

    @Test func aDetailedAnswerIsOneGenerationWithTheStylesReminderAndTheWholeBudget() async throws {
        let (system, styleReminder) = p.promptFor("detailed", customPrompt: nil)
        let shortReminder = p.promptFor("succinct", customPrompt: nil).styleReminder
        let model = Model("Magma rises through the crust [1]. Etna is 3,357 m high [1].")
        let req = StagedRequest(query: "How do volcanoes form?", systemPrompt: system, shortReminder: shortReminder, styleReminder: styleReminder, maxTokens: 1024)
        let events = try await collect(staged().answer(req, load: { model }, shouldStop: { false }))
        #expect(model.prompts.count == 1)
        #expect(model.budgets == [1024])
        #expect(model.prompts[0].contains("(Response style: \(reminder))"))
        // The sources still come first, and the numbers are still checked.
        let firstStep = events.compactMap { if case .step(let s) = $0 { s } else { nil } }.first
        #expect(firstStep == .sources)
        let cards = try #require(events.firstIndex { if case .cards = $0 { true } else { false } })
        let piece = try #require(events.firstIndex { if case .piece = $0 { true } else { false } })
        #expect(cards < piece)
        let done = try #require(events.compactMap { if case .done(let d) = $0 { d } else { nil } }.first)
        #expect(done.text == "Magma rises through the crust [1]. Etna is 3,357 m high [1].")
        #expect(done.unsupported == [])
    }

    @Test func aShortAnswerIsOneGenerationAtTheShortCapWithSuccinctsReminder() async throws {
        let shortReminder = try #require(p.promptFor("succinct", customPrompt: nil).styleReminder)
        let model = Model("Magma rises [1].")
        let req = StagedRequest(query: "How do volcanoes form?", systemPrompt: "You are BOAR.", shortReminder: shortReminder, styleReminder: nil, maxTokens: 1024)
        _ = try await collect(staged().answer(req, load: { model }, shouldStop: { false }))
        #expect(model.budgets == [StagedAnswer.introTokens])
        #expect(model.prompts[0].contains("(Response style: \(shortReminder))"))
    }

    /// android ThinkingModelTest: a Detailed answer has the whole budget from the start, so a reasoning model is never redone.
    @Test func aDetailedStagedAnswerHasTheWholeBudgetFromTheStartSoAReasoningModelIsNeverRedone() async throws {
        let model = Model("<think>hmm</think>Canberra was a compromise [1].")
        let req = StagedRequest(query: "Why was Canberra built?", systemPrompt: "You are BOAR.", shortReminder: "Keep it short.", styleReminder: "Be thorough.", maxTokens: 1024)
        let events = try await collect(staged().answer(req, load: { model }, shouldStop: { false }))
        #expect(model.budgets == [1024])
        #expect(!events.contains { if case .restart = $0 { true } else { false } })
        let done = try #require(events.compactMap { if case .done(let d) = $0 { d } else { nil } }.first)
        #expect(done.text == "Canberra was a compromise [1].")
    }

    /// The chat builds the request as Android's does, from the style's two lines, and appends each piece as it comes.
    @Test func theChatWritesAStagedAnswerWithNoDetailsTurn() throws {
        let chat = try AppSource.text("App/Sources/Model/ChatController.swift")
        #expect(!chat.contains(".details"))
        #expect(chat.contains("shortReminder: reminders.short, styleReminder: reminders.style"))
        #expect(chat.contains("case .piece(_, let piece):"))
        #expect(chat.contains("onPiece(piece)"))
    }
}
