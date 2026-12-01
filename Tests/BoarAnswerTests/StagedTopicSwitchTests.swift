import BoarCore
import BoarRAG
import Foundation
import Testing

@testable import BoarAnswer

/// BOAR-78 (android F3, 25 Nov): the details step stays on the question's topic when the chat switches topic
/// (android StagedTopicSwitchTest).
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
        let req = StagedRequest(query: q, systemPrompt: "You are BOAR.", introReminder: "Keep it short.", detailsReminder: "Be thorough.", maxTokens: 512, history: Self.countries)
        var out: [StagedEvent] = []
        for try await e in staged.answer(req, load: { model }, shouldStop: { false }) { out.append(e) }
        return out
    }

    @Test func aNewTopicWithNoSourcesIsTheIntroAlone() async throws {
        let model = Model("eos", "20% de 300 é 60.", "Brazil and Russia…")
        let events = try await run("quanto e 20% de 300", model, irrelevant: true) { _ in [] }
        #expect(model.prompts.count == 1)
        #expect(!events.contains { if case .step(.details) = $0 { true } else { false } })
        let done = events.compactMap { if case .done(let d) = $0 { d } else { nil } }
        #expect(done.count == 1 && done.first?.text == "20% de 300 é 60.")
    }

    @Test func aNewTopicCutAtTheIntrosCapGoesOnWithoutTheEarlierTurns() async throws {
        let model = Model("length", "def sort(xs):", "    return sorted(xs)")
        _ = try await run("write a python function to sort a list", model, irrelevant: true) { _ in [] }
        #expect(model.prompts.count == 2)
        #expect(!model.prompts[1].contains("Brazil"))
        #expect(model.prompts[1].contains("def sort(xs):"))
    }

    @Test func aNewTopicWithSourcesGetsDetailsFromItsOwnSourcesNotTheEarlierTurns() async throws {
        let model = Model("eos", "Volcanoes form where magma rises [1].", "More [1].")
        let volcano = Chunk(chunkId: "v1", docId: "volcano", title: "Volcano", body: "A volcano forms where magma rises through the crust.")
        _ = try await run("How do volcanoes form in Iceland?", model) { _ in [volcano] }
        #expect(model.prompts.count == 2)
        #expect(!model.prompts[1].contains("Russia"))
    }

    @Test func aFollowUpKeepsTheEarlierTurnsInItsDetails() async throws {
        let model = Model("eos", "A capital do Brasil é Brasília [1].", "Mais [1].")
        // Its own words find nothing; the earlier question's do.
        _ = try await run("e a capital?", model) { s in s.contains("Brazil") ? [Self.brazil] : [] }
        #expect(model.prompts.count == 2)
        #expect(model.prompts[1].contains("Russia is larger in area"))
    }

    /// CodeRabbit on android BOAR-78: a short question with no name of its own is a follow-up only when its own words
    /// found nothing.
    @Test func aShortNewTopicThatFindsItsOwnSourcesLeavesTheEarlierTurnsOut() async throws {
        let model = Model("eos", "Plants make sugar from light [1].", "More [1].")
        let leaf = Chunk(chunkId: "p1", docId: "photosynthesis", title: "Photosynthesis", body: "Photosynthesis turns light, water and CO2 into sugar.")
        _ = try await run("what is photosynthesis?", model) { s in s.contains("photosynthesis") && !s.contains("Brazil") ? [leaf] : [] }
        #expect(model.prompts.count == 2)
        #expect(!model.prompts[1].contains("Russia"))
    }
}
