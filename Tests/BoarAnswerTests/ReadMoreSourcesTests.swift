import BoarCore
import BoarModels
import BoarRAG
import Foundation
import Testing

@testable import BoarAnswer

/// Read more sources (adam, 1 Dec): S1-1000 only on a 12 GB phone, in the chat when the switch is on and in Deep Research;
/// everywhere else D, the prompt byte for byte as before (android ReadMoreSourcesTest, f5eab2e8, 791ae862).
struct ReadMoreSourcesTests {
    private let gb: Int64 = 1024 * 1024 * 1024
    /// What a 12 GB phone and an 8 GB one report.
    private var twelve: Int64 { gb * 107 / 10 }
    private var eight: Int64 { gb * 73 / 10 }

    private final class Model: TextModelSession, @unchecked Sendable {
        let info = ModelInfo(name: "fake.gguf", backend: "test")
        let capabilities = ModelCapabilities(hasChatTemplate: false, acceptsRawPrompt: true)
        let requests = Log<GenerationRequest>()
        var prompts: [String] { requests.all.map { if case .prompt(let p) = $0.input { p } else { "" } } }
        func cancel() {}
        func close() async {}
        func generate(_ request: GenerationRequest) -> AsyncThrowingStream<GenerationEvent, Error> {
            requests.add(request)
            return AsyncThrowingStream { c in
                c.yield(.piece("Magma rises [1]."))
                c.yield(.done(GenerationMetrics(generatedTokens: 1, stopReason: "eos")))
                c.finish()
            }
        }
    }

    private static let lead = Chunk(chunkId: "v0", docId: "volcano", title: "Volcano", body: "A volcano forms where magma rises through the crust of a planet.")
    private static let etna = Chunk(chunkId: "v1", docId: "volcano", title: "Volcano", body: "Mount Etna in Sicily is one of the most active volcanoes and erupts every few years.")
    private static let ring = Chunk(chunkId: "v2", docId: "volcano", title: "Volcano", body: "The Ring of Fire around the Pacific holds most of the volcanoes on Earth.")
    private static let q = "How do volcanoes form?"

    /// A knowledge base with the Volcano article's three parts, and the reader over it.
    private func more() throws -> MoreOfArticle {
        let kb = try KnowledgeBase(db: SqliteDatabase.inMemory())
        try kb.insertChunk(Self.lead, embedding: [1, 0, 0])
        try kb.insertChunk(Self.etna, embedding: [0.6, 0.8, 0])
        try kb.insertChunk(Self.ring, embedding: [0.9, 0.1, 0])
        return MoreOfArticle(kb: kb, packs: { [] }, embed: { _ in [1, 0, 0] })
    }

    private func request() -> StagedRequest {
        StagedRequest(query: Self.q, systemPrompt: "You are BOAR.", shortReminder: "Keep it short.", styleReminder: "Be thorough.", maxTokens: 512)
    }

    private func staged(_ context: (@Sendable (String, [Chunk], String) async -> Compress.Result)?) async throws -> (Model, StagedDone) {
        let model = Model()
        let engine = StagedAnswer(retrieve: { _, _ in [Self.lead] }, classify: { _ in "explanation" }, retrievalIrrelevant: { _ in false }, context: context)
        var done: StagedDone?
        for try await e in engine.answer(request(), load: { model }, shouldStop: { false }) { if case .done(let d) = e { done = d } }
        return (model, try #require(done))
    }

    @Test func aPhoneQualifiesFrom10GiBTheSameRuleAsLingsFineFromRam() throws {
        #expect(SearchArm.qualifies(totalRamBytes: twelve))
        #expect(!SearchArm.qualifies(totalRamBytes: eight))
        #expect(!SearchArm.qualifies(totalRamBytes: 0))
        #expect(SearchArm.qualifies(totalRamBytes: SetupModel.recommendDefaultMinRamBytes))
        #expect(!SearchArm.qualifies(totalRamBytes: SetupModel.recommendDefaultMinRamBytes - 1))
        // Ling-3.0-tiny's catalog entry says the same threshold, so both move together.
        let catalog = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/BoarModels/Resources/catalog.json")
        let text = try String(contentsOf: catalog, encoding: .utf8)
        let m = try #require(text.firstMatch(of: /"fineFromRamGiB"\s*:\s*(\d+)/))
        #expect(SetupModel.recommendDefaultMinRamBytes == Int64(m.1)! * gb)
    }

    @Test func switchOnAnd12GBReadS1ButAnEightGBPhoneOrTheSwitchOffStayD() {
        #expect(SearchArm.forChat(readMoreSources: true, totalRamBytes: twelve) == SearchArm.s1_1000)
        #expect(SearchArm.forChat(readMoreSources: true, totalRamBytes: eight) == SearchArm.d)
        #expect(SearchArm.forChat(readMoreSources: false, totalRamBytes: twelve) == SearchArm.d)
        #expect(SearchArm.forChat(readMoreSources: false, totalRamBytes: eight) == SearchArm.d)
        #expect(SearchArm.budget(SearchArm.s1_1000) == 1000)
        #expect(SearchArm.budget(SearchArm.d) == nil)
    }

    // CodeRabbit: about 1,300 prompt tokens plus a 1,024-token answer don't fit a 2,048-token context.
    @Test func aContextUnder4096TokensStaysDInTheChatAndInDeepResearch() {
        #expect(SearchArm.forChat(readMoreSources: true, totalRamBytes: twelve, contextTokens: 2048) == SearchArm.d)
        #expect(SearchArm.forDeepResearch(totalRamBytes: twelve, contextTokens: 3072) == SearchArm.d)
        #expect(SearchArm.forChat(readMoreSources: true, totalRamBytes: twelve, contextTokens: 4096) == SearchArm.s1_1000)
        #expect(SearchArm.forDeepResearch(totalRamBytes: twelve, contextTokens: 8192) == SearchArm.s1_1000)
    }

    @Test func deepResearchReadsS1On12GBWhateverTheSwitchDBelow() {
        #expect(SearchArm.forDeepResearch(totalRamBytes: twelve) == SearchArm.s1_1000)
        #expect(SearchArm.forDeepResearch(totalRamBytes: eight) == SearchArm.d)
        #expect(SearchArm.forDeepResearch(totalRamBytes: 0) == SearchArm.d)
    }

    @Test func dHasNoBuilderSoTheDefaultAnswersSourcesAndPromptAreByteIdenticalToToday() async throws {
        let more = try more()
        #expect(more.contextFor(SearchArm.d) == nil)
        #expect(more.researchFor(SearchArm.d) == nil)
        let (today, todayDone) = try await staged(nil)
        let arms = [
            SearchArm.forChat(readMoreSources: false, totalRamBytes: twelve), SearchArm.forChat(readMoreSources: true, totalRamBytes: eight),
            SearchArm.forChat(readMoreSources: false, totalRamBytes: eight),
        ]
        for arm in arms {
            let (model, done) = try await staged(more.contextFor(arm))
            #expect(model.prompts == today.prompts)
            #expect(done.sources == todayDone.sources)
        }
        #expect(Compress.forAnswer(Self.q, [Self.lead], taskType: "explanation").chunks == todayDone.sources)
    }

    @Test func switchOn12GBTheStagedAnswerReadsMoreOfTheTopArticleAfterTodaysSources() async throws {
        let (today, todayDone) = try await staged(nil)
        let (model, done) = try await staged(try more().contextFor(SearchArm.forChat(readMoreSources: true, totalRamBytes: twelve)))
        // Today's sources first, then the article's other parts (the closest to the question first in the fill, in article order in the prompt).
        #expect(Array(done.sources.prefix(todayDone.sources.count)) == todayDone.sources)
        #expect(done.sources.dropFirst(todayDone.sources.count).map(\.chunkId) == ["v1", "v2"])
        #expect(try #require(model.prompts.first).contains("Mount Etna in Sicily"))
        #expect(try #require(model.prompts.first).contains("The Ring of Fire"))
        #expect(!(try #require(today.prompts.first)).contains("Mount Etna in Sicily"))
    }

    @Test func switchOn12GBThePlainPipelineReadsTheSameMoreSources() async throws {
        let model = Model()
        let pipeline = AnswerPipeline(
            session: model, retrieve: { _, _ in [Self.lead] }, classify: { _ in "explanation" }, retrievalIrrelevant: { _ in false },
            context: try more().contextFor(SearchArm.forChat(readMoreSources: true, totalRamBytes: twelve))
        )
        var sources: [Chunk] = []
        for try await e in pipeline.answer(AnswerRequest(query: Self.q, systemPrompt: "You are BOAR.", styleReminder: "Be thorough.", maxTokens: 512)) {
            if case .sources(let chunks, _, _, _) = e { sources = chunks }
        }
        #expect(sources.map(\.chunkId).filter { $0 != "v0" } == ["v1", "v2"])
        #expect(try #require(model.prompts.first).contains("Mount Etna in Sicily"))
    }

    private final class Recorder: StageGenerator, @unchecked Sendable {
        private let lock = NSLock()
        private var recorded: [(system: String, user: String)] = []
        var calls: [(system: String, user: String)] { lock.withLock { recorded } }
        func generate(system: String, user: String, nPredict: Int, temperature: Float, timeoutMs: Int64?, onToken: (@Sendable (String) -> Void)?) async throws -> GenResult {
            lock.withLock { recorded.append((system, user)) }
            return GenResult(text: system.hasPrefix("You plan") ? "How do volcanoes form from magma?\nWhere are most volcanoes on Earth?" : "Magma rises [1].")
        }
    }

    private func research(_ totalRam: Int64?) async throws -> Recorder {
        let gen = Recorder()
        let moreSources = try totalRam.flatMap { try more().researchFor(SearchArm.forDeepResearch(totalRamBytes: $0)) }
        _ = try await DeepResearch(generator: gen, retrieve: { _, _ in [Self.lead] }, timeoutFor: { _ in nil }, moreSources: moreSources)
            .run("How do volcanoes form and where are they?", systemPrompt: nil, history: nil, maxTokens: 512)
        return gen
    }

    @Test func deepResearchOn12GBReadsMoreOfTheArticleInEachSubQuestionOn8GBAsToday() async throws {
        let today = try await research(nil)
        let small = try await research(eight)
        #expect(today.calls.map(\.user) == small.calls.map(\.user))
        let big = try await research(twelve)
        let steps = big.calls.filter { $0.user.contains("Mount Etna in Sicily") }
        #expect(steps.count >= 2)
        for step in steps { #expect(step.user.contains("The Ring of Fire")) }
        #expect(today.calls.allSatisfy { !$0.user.contains("Mount Etna in Sicily") })
    }

    // The app's wiring (android ReadMoreSourcesWiringTest): the switch, the chat, Deep Research and the receipt.
    // adam, Dec 6: the row moves from its own Answers section into Chats, still only on a 12 GB phone (android 902f5e2d).
    @Test func settingsShowsTheSwitchInChatsOnlyOnAPhoneThatQualifiesNotInSimple() throws {
        let chats = try AppSource.text("App/Features/Settings/SettingsMemorySection.swift")
        #expect(chats.contains("!Edition.isSimple && SearchArm.qualifies(totalRamBytes: services.totalRamBytes)"))
        let row = #"SettingsLabel("Read more sources", symbol: Symbols.sources)"#
        #expect(chats.components(separatedBy: row).count == 2)
        let gated = try AppSource.slice(chats, after: "// Read more sources (adam", before: row)
        #expect(gated.contains("if readMoreShown {"))
        #expect(chats.contains("$0.readMoreSources = $1"))
        // No Answers section any more, nor its file.
        let settings = try AppSource.text("App/Features/Settings/SettingsScreen.swift")
        #expect(!settings.contains("SettingsAnswersSection"))
        #expect(!FileManager.default.fileExists(atPath: Fixtures.root.appending(path: "App/Features/Settings/SettingsAnswersSection.swift").path))
        let strings = try AppSource.text("App/Resources/Localizable.xcstrings")
        for key in ["\"Read more sources\"", "\"Reads more of the top articles, so the first word takes longer.\""] {
            #expect(strings.contains(key), "\(key)")
        }
        #expect(strings.contains("Ler mais fontes"))
        for lang in ["en", "pt"] {
            let guide = try AppSource.text("App/Resources/Data/boar-guide-\(lang).md")
            #expect(!guide.contains("Answers (only on") && !guide.contains("Respostas (só"), Comment(rawValue: lang))
        }
        #expect(try AppSource.text("App/Resources/Data/boar-guide-en.md").contains("Chats (Haptics, Show speed while answering, Read more sources on a phone with 12 GB of memory,"))
        #expect(try AppSource.text("App/Resources/Data/boar-guide-pt.md").contains("Conversas (Feedback tátil, Mostrar a velocidade ao responder, Ler mais fontes num aparelho com 12 GB de memória,"))
    }

    @Test func theChatsStagedAnswerItsPipelineAndDeepResearchTakeTheOneBuilderAndTheReceiptSaysTheArm() throws {
        let chat = try AppSource.text("App/Sources/Model/ChatController.swift")
        #expect(chat.contains("SearchArm.forChat(readMoreSources: settings.readMoreSources, totalRamBytes: services.totalRamBytes, contextTokens: services.host.openedContext)"))
        #expect(chat.contains("SearchArm.forDeepResearch(totalRamBytes: services.totalRamBytes, contextTokens: openedContext)"))
        #expect(chat.contains("context: services.moreOfArticle.contextFor(chatArm)"))
        #expect(chat.contains("moreSources: services.moreOfArticle.researchFor(deepArm)"))
        #expect(chat.contains("searchArm: searchArm)"))
        let types = try AppSource.text("App/Sources/Model/ChatTypes.swift")
        #expect(types.contains(#"o["searchArm"] = .string(searchArm)"#))
        #expect(types.contains(#"searchArm: o["searchArm"]?.stringValue"#))
    }
}
