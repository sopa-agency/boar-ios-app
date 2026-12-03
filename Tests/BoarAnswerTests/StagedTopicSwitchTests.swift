import BoarCore
import BoarRAG
import Foundation
import Testing

@testable import BoarAnswer

/// BOAR-78 (android F3, 25 Nov): the details step wrote on the earlier topic when the chat switched topic. Since Dec 1 a
/// staged answer is one generation, so there is no step to drift: each case is answered once (android StagedTopicSwitchTest).
struct StagedTopicSwitchTests {
    /// A scripted model: reply n answers the n-th generation, every one ending with `stop`.
    private final class Model: TextModelSession, @unchecked Sendable {
        let info = ModelInfo(name: "fake.gguf", backend: "test")
        let capabilities = ModelCapabilities(hasChatTemplate: false, acceptsRawPrompt: true)
        private let stop: String
        private let replies: [String]
        let requests = Log<GenerationRequest>()

        init(_ stop: String, _ replies: String...) { self.stop = stop; self.replies = replies }

        /// The raw prompts asked, in order.
        var prompts: [String] { requests.all.map { if case .prompt(let p) = $0.input { p } else { "" } } }

        func cancel() {}
        func close() async {}
        func generate(_ request: GenerationRequest) -> AsyncThrowingStream<GenerationEvent, Error> {
            requests.add(request)
            let reply = replies[requests.all.count - 1]
            let stop = stop
            return AsyncThrowingStream { c in
                c.yield(.piece(reply))
                c.yield(.done(GenerationMetrics(generatedTokens: 1, stopReason: stop)))
                c.finish()
            }
        }
    }

    private static let countries = ConversationHistory(summary: nil, turns: [
        ConversationTurn(role: "user", text: "Compare the population and area of Brazil and Russia"),
        ConversationTurn(role: "assistant", text: "Russia is larger in area; Brazil has more people [1]."),
    ])
    private static let brazil = Chunk(chunkId: "b1", docId: "brazil", title: "Brazil", body: "Brazil's capital is Brasília. Brazil has 203 million people.")

    private func run(_ q: String, _ model: Model, irrelevant: Bool = false, found: @escaping @Sendable (String) -> [Chunk]) async throws -> [StagedEvent] {
        let staged = StagedAnswer(retrieve: { s, _ in found(s) }, classify: { _ in irrelevant ? "calculate" : "explanation" }, retrievalIrrelevant: { _ in irrelevant })
        let req = StagedRequest(query: q, systemPrompt: "You are BOAR.", shortReminder: "Keep it short.", styleReminder: "Be thorough.", maxTokens: 512, history: Self.countries)
        var out: [StagedEvent] = []
        for try await e in staged.answer(req, load: { model }, shouldStop: { false }) { out.append(e) }
        return out
    }

    @Test func aNewTopicWithNoSourcesIsOneAnswerTheF3Case() async throws {
        let model = Model("eos", "20% de 300 é 60.")
        let events = try await run("quanto e 20% de 300", model, irrelevant: true) { _ in [] }
        #expect(model.prompts.count == 1)
        let done = events.compactMap { if case .done(let d) = $0 { d } else { nil } }
        #expect(done.count == 1 && done.first?.text == "20% de 300 é 60.")
    }

    @Test func aLongAnswerIsWrittenInOneGoWithTheWholeBudgetNeverContinuedFromTheEarlierTopic() async throws {
        let model = Model("length", "def sort(xs):\n    return sorted(xs)")
        _ = try await run("write a python function to sort a list", model, irrelevant: true) { _ in [] }
        #expect(model.prompts.count == 1)
        #expect(model.requests.all.map(\.sampling.nPredict) == [512])
    }

    @Test func aFollowUpIsSearchedWithTheEarlierQuestionAndAnsweredOnce() async throws {
        let model = Model("eos", "A capital do Brasil é Brasília [1].")
        // Its own words find nothing; the earlier question's do.
        let events = try await run("e a capital?", model) { s in s.contains("Brazil") ? [Self.brazil] : [] }
        #expect(model.prompts.count == 1)
        let done = events.compactMap { if case .done(let d) = $0 { d } else { nil } }
        #expect(done.first?.sources.map(\.docId) == ["brazil"])
    }
}
