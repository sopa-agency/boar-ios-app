import BoarCore
import Foundation
import Testing

@testable import BoarAnswer
@testable import BoarRAG

/// The answer paths of "nothing relevant found" (android NothingRelevantTest and HealthMeaningTest): when the search sent
/// nothing, AnswerPipeline and StagedAnswer add NothingRelevant's note, its first-aid wording for a health question, and the
/// word the search declined for. They flip process-wide switches, so the suite runs serialized.
@Suite(.serialized) struct NothingRelevantAnswerTests {
    private static let search = "What is Glamsterveld?"
    private static let invented = "What are post-quantum signature schemes based on Zorblatt hash functions?"
    private static let twisted = "I twisted my ankle and it's swollen. What should I do?"
    // No health word and no health route: only the meaning can tell.
    private static let plain = "my 2 year old just drank some of the blue stuff under the sink what do i do"
    private static let r2 = SearchModelFloors.graniteR2Sha256

    init() { Self.restore() }

    private static func restore() {
        NothingRelevant.enabled = true
        NothingRelevant.healthSafe = true
        HealthMeaning.enabled = true
        HealthMeaning.clear()
    }

    /// The raw prompt a model without a chat template was asked.
    private func prompt(_ s: FakeSession) -> String {
        let all = s.requests.all
        #expect(all.count == 1)
        guard let first = all.first, case .prompt(let p) = first.input else { Issue.record("expected a raw prompt"); return "" }
        return p
    }

    private func pipeline(_ s: FakeSession, task: String = "lookup", irrelevant: Bool = false, _ found: @escaping @Sendable (String, Int) async throws -> [Chunk]) -> AnswerPipeline {
        AnswerPipeline(session: s, retrieve: found, classify: { _ in task }, retrievalIrrelevant: { _ in irrelevant })
    }

    private func staged(_ found: @escaping @Sendable (String, Int) async throws -> [Chunk]) -> StagedAnswer {
        StagedAnswer(retrieve: found, classify: { _ in "lookup" }, retrievalIrrelevant: { _ in false })
    }

    private func drain(_ stream: AsyncThrowingStream<AnswerEvent, Error>) async throws { for try await _ in stream {} }
    private func drain(_ stream: AsyncThrowingStream<StagedEvent, Error>) async throws { for try await _ in stream {} }

    private func ask(pipeline p: AnswerPipeline, _ q: String) async throws { try await drain(p.answer(AnswerRequest(query: q, systemPrompt: "You are BOAR."))) }
    private func ask(staged p: StagedAnswer, _ s: FakeSession, _ q: String) async throws {
        try await drain(p.answer(StagedRequest(query: q, systemPrompt: "You are BOAR.", shortReminder: "Keep it short.", styleReminder: nil, maxTokens: 512), load: { s }, shouldStop: { false }))
    }

    private static let none: @Sendable (String, Int) async throws -> [Chunk] = { _, _ in [] }

    @Test func theChatsAnswerPathsAddTheNoteWhenTheSearchSentNothing() async throws {
        let m = FakeSession(template: false, pieces: ["I don't know."])
        try await ask(pipeline: pipeline(m, Self.none), Self.search)
        #expect(prompt(m).contains(NothingRelevant.NOTE_EN), "\(prompt(m))")
        let s = FakeSession(template: false, pieces: ["I don't know."])
        try await ask(staged: staged(Self.none), s, Self.search)
        #expect(prompt(s).contains(NothingRelevant.NOTE_EN), "\(prompt(s))")
    }

    @Test func noNoteWhenTheTaskDoesntSearchWhenSourcesCameOrWithTheSwitchOff() async throws {
        let calc = FakeSession(template: false, pieces: ["4"])
        try await ask(pipeline: pipeline(calc, task: "calculate", irrelevant: true, Self.none), "What is 2 + 2?")
        #expect(!(prompt(calc)).contains(NothingRelevant.NOTE_EN))
        let found = FakeSession(template: false, pieces: ["Amsterdam."])
        let src = [Chunk(chunkId: "c", docId: "d", title: "Amsterdam", body: "Amsterdam is the capital of the Netherlands.")]
        try await ask(pipeline: pipeline(found, { _, _ in src }), "What is Amsterdam?")
        #expect(!(prompt(found)).contains(NothingRelevant.NOTE_EN))
        NothingRelevant.enabled = false
        let off = FakeSession(template: false, pieces: ["I don't know."])
        try await ask(pipeline: pipeline(off, Self.none), Self.search)
        #expect(!(prompt(off)).contains(NothingRelevant.NOTE_EN))
    }

    @Test func aSearchThatFoundAPassageTooLongForThePromptGetsNoNothingFoundNote() async throws {
        // One sentence of about 1,900 characters: over the lookup budget, so Compress sends none of it.
        let long = [Chunk(chunkId: "c", docId: "d", title: "Amsterdam", body: "Amsterdam " + String(repeating: "is a city with canals and bridges and museums ", count: 42) + ".")]
        let m = FakeSession(template: false, pieces: ["Yes."])
        try await ask(pipeline: pipeline(m, { _, _ in long }), "What is Amsterdam?")
        #expect(!(prompt(m)).contains(NothingRelevant.NOTE_EN), "\(prompt(m))")
        let s = FakeSession(template: false, pieces: ["Yes."])
        try await ask(staged: staged({ _, _ in long }), s, "What is Amsterdam?")
        #expect(!(prompt(s)).contains(NothingRelevant.NOTE_EN), "\(prompt(s))")
    }

    @Test func theChatsAnswerNamesTheWordItsSearchDeclinedFor() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("boar-nothing-answer-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let copy = dir.appendingPathComponent("mini.sqlite")
        try FileManager.default.copyItem(at: Fixtures.golden.appendingPathComponent("packs/mini.sqlite"), to: copy)
        let db = try SqliteDatabase(path: copy.path)
        try db.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('language', ?)", args: [.text("en")])
        let packs: [OpenPack] = [.format2("local-mini", try WikiPack.open(db: db, zstd: ZstdDecoder()))]
        let r = Retriever(
            kb: try KnowledgeBase(db: SqliteDatabase.inMemory()), packs: { packs },
            embed: { _ in var v = [Float](repeating: 0, count: 384); v[1] = 1; return v }, lexicon: { PtLexicon.Lexicon([:]) }, floors: .graniteR2
        )
        r.nothingRelevantMinArticles = 0
        let m = FakeSession(template: false, pieces: ["I don't know."])
        try await ask(pipeline: pipeline(m, { q, k in try await r.retrieve(q, topK: k) }), Self.invented)
        #expect(prompt(m).contains("\u{201C}Zorblatt\u{201D}"), "\(prompt(m))")
    }

    // MARK: health and first aid (health-check-20261205)

    @Test func theChatsAnswerPathsGiveAHealthQuestionTheFirstAidNote() async throws {
        let m = FakeSession(template: false, pieces: ["Rest it."])
        try await ask(pipeline: pipeline(m, Self.none), Self.twisted)
        #expect(prompt(m).contains(NothingRelevant.HEALTH_USER_EN) && !(prompt(m)).contains(NothingRelevant.USER_EN), "\(prompt(m))")
        let s = FakeSession(template: false, pieces: ["Rest it."])
        try await ask(staged: staged(Self.none), s, Self.twisted)
        #expect(prompt(s).contains(NothingRelevant.HEALTH_USER_EN) && !(prompt(s)).contains(NothingRelevant.USER_EN), "\(prompt(s))")
        let other = FakeSession(template: false, pieces: ["I don't know."])
        try await ask(staged: staged(Self.none), other, Self.search)
        #expect(prompt(other).contains(NothingRelevant.USER_EN), "\(prompt(other))")
    }

    @Test func withTheHealthSwitchOffAHealthQuestionGetsThePlainNote() async throws {
        NothingRelevant.healthSafe = false
        let m = FakeSession(template: false, pieces: ["Rest it."])
        try await ask(pipeline: pipeline(m, Self.none), Self.twisted)
        #expect(prompt(m).contains(NothingRelevant.USER_EN) && !(prompt(m)).contains(NothingRelevant.HEALTH_USER_EN), "\(prompt(m))")
    }

    // MARK: health by meaning (HealthMeaningTest)

    @Test func theChatsAnswerPathsGiveTheFirstAidNoteToAQuestionHealthOnlyByMeaning() async throws {
        let w = HealthMeaning.WEIGHTS
        let norm = Float(w.reduce(0.0) { $0 + Double($1 * $1) }.squareRoot())
        HealthMeaning.remember(Self.plain, w.map { $0 / norm }, Self.r2)
        let m = FakeSession(template: false, pieces: ["ok"])
        try await ask(pipeline: pipeline(m, Self.none), Self.plain)
        #expect(prompt(m).contains(NothingRelevant.HEALTH_USER_EN) && !(prompt(m)).contains(NothingRelevant.USER_EN), "\(prompt(m))")
        let s = FakeSession(template: false, pieces: ["ok"])
        try await ask(staged: staged(Self.none), s, Self.plain)
        #expect(prompt(s).contains(NothingRelevant.HEALTH_USER_EN) && !(prompt(s)).contains(NothingRelevant.USER_EN), "\(prompt(s))")
        HealthMeaning.enabled = false
        let off = FakeSession(template: false, pieces: ["ok"])
        try await ask(pipeline: pipeline(off, Self.none), Self.plain)
        #expect(prompt(off).contains(NothingRelevant.USER_EN), "\(prompt(off))")
    }
}
