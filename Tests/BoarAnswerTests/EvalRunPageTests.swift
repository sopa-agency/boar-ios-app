import BoarCore
import Foundation
import Testing

@testable import BoarAnswer

/// Android's SetupForChatTest (wizard step 5, adam, Nov 28: "ok"): a run with a Custom setup offers "Use this setup in
/// chat"; Auto runs, and runs whose setup the chat already has, offer nothing.
struct SetupForChatTests {
    let custom = EngineTweaks(contextTokens: 2048)

    @Test func aCustomRunTheChatDoesNotHaveYetIsOffered() {
        #expect(SetupForChat.offer(run: custom, chat: EngineTweaks()) == custom)
        #expect(SetupForChat.offer(run: nil, chat: EngineTweaks()) == nil)
        #expect(SetupForChat.offer(run: custom, chat: custom) == nil)
    }

    @Test func aRunsMetaKeepsItsCustomSetup() throws {
        let meta = RunMeta(runId: "r", createdAt: 5, tweaks: custom)
        let back = try JSONDecoder().decode(RunMeta.self, from: JSONEncoder().encode(meta))
        #expect(back.tweaks == custom)
        #expect(try JSONDecoder().decode(RunMeta.self, from: Data(#"{"runId":"r","createdAt":5}"#.utf8)).tweaks == nil)
    }
}

/// Android's RunBackTest (adam, 30 Nov: "the back button doesn't work while running").
struct RunBackTests {
    @Test func whileARunGoesBackStaysAndSaysToStopFirst() { #expect(RunBack.onBack(running: true) == .stopFirst) }

    @Test func afterStopOrWhenTheRunEndsBackLeaves() { #expect(RunBack.onBack(running: false) == .leave) }
}

/// Android's ExportNameTest (adam, 30 Nov: "instead just eva, write boar-eval-… clear the date format more human reading").
struct ExportNameTests {
    @Test func aRunsFileIsBoarEvalWithItsStartInThePhonesTime() throws {
        let sp = try #require(TimeZone(identifier: "America/Sao_Paulo"))
        #expect(ExportName.of("eval-2026-11-30T22-39-50-280Z", "jsonl", zone: sp) == "boar-eval-2026-11-30-1939.jsonl")
        #expect(ExportName.of("eval-2026-11-30T22-39-50-280Z", "csv", zone: sp) == "boar-eval-2026-11-30-1939.csv")
    }

    @Test func aRunIdItCantReadKeepsAPlainName() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        #expect(ExportName.of(nil, "jsonl", zone: utc) == "boar-eval.jsonl")
        #expect(ExportName.of("odd-id", "csv", zone: utc) == "boar-eval-odd-id.csv")
    }
}

/// Android's AnswerCardsTest (adam's approved answer cards, 30 Nov).
struct AnswerCardsTests {
    private func line(_ topic: String) -> Scorecard.TopicLine { Scorecard.TopicLine(topic: topic, passed: 0, checked: 0, toRead: 0, total: 0) }
    private func row(_ q: String, _ topic: String, _ model: String, _ pass: String, _ v: Scorecard.Verdict) -> Scorecard.RowResult {
        Scorecard.RowResult(queryId: q, topic: topic, modelId: model, pass: pass, verdict: v, checks: [], toRead: "")
    }

    @Test func sourcesShowOnceEachInTheOrderRetrieved() {
        #expect(AnswerCards.chips(["Brazil", "Electrical systems", "Mains electricity", " Mains electricity", "brazil", ""])
            == ["Brazil", "Electrical systems", "Mains electricity"])
    }

    @Test func answersGroupByModelAndStyleInRunOrderByTopicInsideWithTheGroupsCounts() {
        let rows = [
            row("a", "health", "qwen", "detailed", .pass),
            row("b", "quick", "qwen", "detailed", .fail),
            row("c", "quick", "lfm", "detailed", .known),
            row("d", "health", "qwen", "detailed", .known),
            row("e", "quick", "qwen", "succinct", .toRead),
        ]
        let groups = AnswerCards.groups(Scorecard.Card(topics: [line("quick"), line("health")], models: [], rows: rows))
        #expect(groups.map { "\($0.modelId ?? "") \($0.pass)" } == ["qwen detailed", "lfm detailed", "qwen succinct"])
        // Topics in the scorecard's order (quick, then health), each answer keeping its place in the run.
        #expect(groups[0].places == [1, 0, 3])
        #expect([groups[0].passed, groups[0].failed, groups[0].known] as [Int] == [1, 1, 1])
        #expect(groups[1].places == [2])
        #expect([groups[1].passed, groups[1].failed, groups[1].known] as [Int] == [0, 0, 1])
        #expect(groups[2].places == [4])
    }
}

/// Android's RunScoreCacheTest (CodeRabbit on EvaluationViewModel.scoreOf: the cache checked only the run's rows, so
/// deleting the run before it kept a stale trend). Its third case, on the controller, is in EvalWizardWiringTests.
struct RunScoreCacheTests {
    private func run(_ id: String, _ rows: Int, _ at: Int64) -> RunMeta { RunMeta(runId: id, createdAt: at, level: "fast", state: RunMeta.stateDone, rows: rows) }

    @Test func aScoreIsReadOnceWhileTheRunAndTheOneBeforeItStay() {
        let cache = RunScoreCache<String>()
        var computed = 0
        let a = run("a", 10, 1), b = run("b", 12, 2)
        for _ in 0..<3 { _ = cache.get(b, previous: a) { computed += 1; return "b vs a" } }
        #expect(computed == 1)
    }

    @Test func deletingOrReplacingTheRunBeforeItComputesTheTrendAgain() {
        let cache = RunScoreCache<String>()
        let a = run("a", 10, 1), b = run("b", 12, 2), z = run("z", 8, 0)
        #expect(cache.get(b, previous: a) { "b vs a" } == "b vs a")
        #expect(cache.get(b, previous: nil) { "b alone" } == "b alone")
        #expect(cache.get(b, previous: z) { "b vs z" } == "b vs z")
        // More rows in the run itself, as before.
        var grown = b
        grown.rows = 13
        #expect(cache.get(grown, previous: z) { "b grew" } == "b grew")
    }
}
