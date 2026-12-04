import BoarCore
import BoarModels
import Foundation
import Testing

@testable import BoarAnswer

/// Android's EvalExtraQuestionsTest (wizard spec step 2, 2.2.0, BOAR-97): the six extra questions are spread by subject
/// into existing topics and lose the name they carried (ids extra-*, category and set "extra"). A request asks for them as
/// "extra".
struct EvalExtraQuestionsTests {
    static let sets = try! EvalSets.bundled()
    static let topics = BenchTopic.bundled()
    let six = ["extra-about-x", "extra-zk-snark", "extra-quadratic-funding", "extra-far-uvc", "extra-zuzalu", "extra-vegan-buenos-aires"]

    @Test func theSixAreExtraIdsCategoryAndSetVersion() {
        #expect(Self.sets.extraSets.map(\.id) == six)
        #expect(Self.sets.extraSets.allSatisfy { $0.category == "extra" && $0.setVersion == "extra-1" })
    }

    @Test func eachSitsInTheTopicOfItsSubjectAndTheOldTopicIsGone() throws {
        #expect(!Self.topics.keys.contains("vitalik"), "\(Self.topics.keys.sorted())")
        func has(_ topic: String, _ ids: String...) throws {
            let t = try #require(Self.topics[topic])
            #expect(t.version == 2, "\(topic)")
            let got = try t.queries(Self.sets).map(\.id)
            for id in ids { #expect(got.contains(id) && t.questions.first { $0.id == id }?.fromSet == true, "\(topic) \(id)") }
        }
        try has("research", "extra-zk-snark", "extra-quadratic-funding")
        try has("health", "extra-far-uvc")
        try has("quick", "extra-about-x", "extra-zuzalu", "extra-vegan-buenos-aires")
    }

    @Test func aRequestAsksForThemAsExtra() throws {
        let request = try DeviceEval.parseRequest(#"{"requestId":"x","queries":["extra"]}"#)
        guard case .ok(_, let queries) = DeviceEval.resolve(request, installed: [ModelRef(id: "m", label: "M")], evalSet: Self.sets.evalSet,
                                                            adaptiveLabel: "Adaptive", extraSets: Self.sets.extraSets) else {
            Issue.record("not resolved")
            return
        }
        #expect(queries.map(\.id) == six)
    }

    @Test func noEvalAssetEvalCodeOrStringNamesHim() throws {
        var files = ["Sources/BoarModels/Resources/eval-set.json", "App/Resources/Localizable.xcstrings"]
        files += try AppSource.swiftFiles(under: "App/Features/Evaluation") + AppSource.swiftFiles(under: "Sources/BoarAnswer/Eval")
        files += BoarData.topicFiles().keys.map { "Sources/BoarModels/Topics/\($0)" }
        let hits = try files.filter { try AppSource.text($0).range(of: "vitalik", options: .caseInsensitive) != nil }
        #expect(hits.isEmpty, "\(hits)")
    }
}

/// Android's ScorecardTitlesTest (wizard spec step 2): scorecard lines carry the topic's title; a topic the app no longer
/// has reads "Older questions".
struct ScorecardTitlesTests {
    private func row(_ topic: String, _ q: String) -> JSONValue {
        .object(["topic": .string(topic), "queryId": .string(q), "modelId": "m", "outcome": "success", "style": "succinct"])
    }

    @Test func aLineHasItsTopicsTitlesAndAnOldTopicHasNone() throws {
        let topics = BenchTopic.bundled()
        let card = Scorecard.of([row("quick", "quick-1"), row("vitalik", "vitalik-zuzalu")], topics: topics)
        let quick = try #require(card.topics.first { $0.topic == "quick" })
        #expect(quick.title == topics["quick"]?.title)
        #expect(quick.titlePt == topics["quick"]?.titlePt)
        #expect(card.topics.first { $0.topic == "vitalik" }?.title == nil)
    }
}

/// Android's TopicSetVersionTest (t9 2144, option b): a topic's new version must not change the set version of a question
/// it did not change, so models run on 2.1.0 (topic v1) compare with later runs.
struct TopicSetVersionTests {
    static let sets = try! EvalSets.bundled()

    private func topic(_ id: String, _ v: Int) throws -> BenchTopic {
        try BenchTopic.parse(try #require(BoarData.topicFiles()["\(id).v\(v).json"]))
    }

    @Test func aV1QuestionKeepsItsSetVersionInV2() throws {
        let bumped = BoarData.topicFiles().keys.compactMap { BenchTopic.fileName($0) }.filter { $0.version == 2 }.map(\.id)
        #expect(!bumped.isEmpty)
        for id in bumped {
            let v1 = Dictionary(try topic(id, 1).queries(Self.sets).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for q in try topic(id, 2).queries(Self.sets) {
                guard let old = v1[q.id] else { continue }
                #expect(old.query == q.query, "\(id) \(q.id) text")
                #expect(old.setVersion == q.setVersion, "\(id) \(q.id)")
            }
        }
    }

    @Test func aQuestionTheTopicAddsOrChangesCarriesTheNewVersion() throws {
        let t = try BenchTopic.parse(Data(#"""
            {"id":"x","version":2,"title":"X","questions":[
            {"id":"a","query":"same","setVersion":"x-v1"},{"id":"b","query":"new"}]}
            """#.utf8))
        let qs = Dictionary(try t.queries(Self.sets).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        #expect(qs["a"]?.setVersion == "x-v1")
        #expect(qs["b"]?.setVersion == "x-v2")
    }

    @Test func theThreeV2TopicsAreReviewed() throws {
        for id in ["quick", "research", "health"] { #expect(try topic(id, 2).status == "reviewed by t9, 27 Nov", "\(id)") }
    }
}

/// Android's ProblemsTopicNameTest (adam, 30 Nov): the topic reads "Known problem prompts"; only its names change.
struct ProblemsTopicNameTests {
    @Test func theProblemsTopicIsNamedKnownProblemPromptsInEnglishAndPortuguese() throws {
        let t = try BenchTopic.parse(try #require(BoarData.topicFiles()["problems.v1.json"]))
        #expect(t.id == "problems")
        #expect(t.title == "Known problem prompts")
        #expect(t.titlePt == "Prompts de problemas conhecidos")
    }
}

/// Android's ScorecardRunScoreTest (adam, Nov 28: "i miss the saved runs score card ... and i would like to see the all
/// questions grouped by theme").
struct ScorecardRunScoreTests {
    private func line(_ topic: String, _ passed: Int, _ checked: Int) -> Scorecard.TopicLine {
        Scorecard.TopicLine(topic: topic, passed: passed, checked: checked, toRead: 0, total: checked)
    }

    private func row(_ q: String, _ topic: String, _ v: Scorecard.Verdict) -> Scorecard.RowResult {
        Scorecard.RowResult(queryId: q, topic: topic, modelId: "m", pass: "succinct", verdict: v, checks: [], toRead: "")
    }

    private func card(_ lines: Scorecard.TopicLine..., rows: [Scorecard.RowResult] = []) -> Scorecard.Card {
        Scorecard.Card(topics: lines, models: [], rows: rows)
    }

    @Test func aRunsScoreAddsItsTopicsAndItsTrendComparesWithTheRunBefore() {
        let now = card(line("quick", 7, 8), line("health", 3, 4))
        #expect(Scorecard.runScore(now) == Scorecard.RunScore(passed: 10, checked: 12, trend: nil))
        #expect(Scorecard.runScore(now, previous: card(line("quick", 5, 8), line("health", 3, 4))).trend == .up)
        #expect(Scorecard.runScore(now, previous: card(line("quick", 8, 8), line("health", 4, 4))).trend == .down)
        #expect(Scorecard.runScore(now, previous: card(line("quick", 10, 12))).trend == .same)
        // Nothing checked: no score to show.
        #expect(Scorecard.runScore(card(line("cards", 0, 0))).trend == nil)
        #expect(Scorecard.runScore(card(line("cards", 0, 0))).checked == 0)
    }

    @Test func answersGroupByTopicInTheScorecardsOrderEachKeepingItsPlaceInTheRun() {
        let rows = [row("a", "quick", .pass), row("b", "health", .fail), row("c", "quick", .toRead)]
        let groups = Scorecard.byTopic(card(line("quick", 1, 1), line("health", 0, 1), rows: rows))
        #expect(groups.map(\.line.topic) == ["quick", "health"])
        #expect(groups[0].places == [0, 2])
        #expect(groups[1].places == [1])
    }
}
