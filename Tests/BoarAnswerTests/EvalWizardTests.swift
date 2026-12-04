import BoarCore
import BoarModels
import Foundation
import Testing

@testable import BoarAnswer

/// Android's BenchWizardPlanTest (wizard spec step 1, 2.2.0, BOAR-97): a plan from the chosen models, a depth and topics;
/// a level no longer picks models.
struct BenchWizardPlanTests {
    private var sets: EvalSets { BenchPresetsTests.sets }
    private var topics: [String: BenchTopic] { BenchPresetsTests.topics }
    private let small = BenchPresetsTests.small, large = BenchPresetsTests.large, phi = BenchPresetsTests.phi

    private func ok(_ p: BenchPresets.Planned) throws -> BenchPlan { try #require(p.plan, Comment(rawValue: p.error ?? "")) }

    @Test func theDepthSetsThePasses() {
        #expect(BenchDepth.quick.passes(deepTopic: true).map(\.key) == ["succinct"])
        #expect(BenchDepth.medium.passes(deepTopic: true).map(\.key) == ["succinct", "detailed"])
        #expect(BenchDepth.complete.passes(deepTopic: true).map(\.key) == ["succinct", "detailed", "deep"])
        #expect(BenchDepth.complete.passes(deepTopic: false).map(\.key) == ["succinct", "detailed"])
    }

    @Test func thePlanRunsExactlyTheChosenModelsInTheOrderGiven() throws {
        let plan = try ok(BenchPresets.wizardPlan([phi, small], depth: .quick, topicIds: ["quick"], topics: topics, sets: sets))
        #expect(plan.models == [phi, small])
        #expect(plan.passes.map(\.key) == ["succinct"])
        #expect(try plan.queries.map(\.id) == topics["quick"]!.queries(sets).map(\.id))
        #expect(plan.preset.depth == .quick)
        #expect(plan.preset.name == "quick-quick")
    }

    @Test func noTopicChosenRunsEveryTopicCoreFirstEachQuestionOnce() throws {
        let plan = try ok(BenchPresets.wizardPlan([large], depth: .medium, topicIds: [], topics: topics, sets: sets))
        #expect(plan.topicOf[plan.queries[0].id] == BenchPresets.core)
        #expect(plan.queries.count == Set(plan.queries.map(\.id)).count)
        #expect(Set(topics.keys) == Set(plan.topicOf.values))
        #expect(plan.answers == plan.queries.count * 2)
    }

    @Test func noModelChosenIsAnErrorAndRequestPresetsKeepTheirLevelsModels() throws {
        #expect(BenchPresets.wizardPlan([], depth: .quick, topicIds: ["quick"], topics: topics, sets: sets).error != nil)
        let adb = try ok(BenchPresets.plan(try #require(BenchPresets.parse("fast-plugins")), installed: [large, small], topics: topics, sets: sets))
        #expect(adb.models == [small])
        #expect(adb.preset.depth == nil)
        #expect(adb.preset.name == "fast-plugins")
    }
}

/// Android's EvalWizardTest (2.2.0, BOAR-97, spec step 3): the wizard's state, driven without the UI. Its two cases that
/// read the UI source are in `EvalWizardWiringTests`.
struct EvalWizardTests {
    let small = ModelRef(id: "qwen3-1.7b", label: "Qwen3 1.7B")
    let big = ModelRef(id: "qwen3-4b", label: "Qwen3 4B")
    let llama = ModelRef(id: "llama-3.2-3b", label: "Llama 3.2 3B")
    var models: [ModelRef] { [small, big, llama] }
    private var sets: EvalSets { BenchPresetsTests.sets }
    private var topics: [String: BenchTopic] { BenchPresetsTests.topics }

    @Test func itStartsOnModelsWithTheRecommendedModelTicked() {
        let w = EvalWizard.start(models, recommended: big.id)
        #expect(w.step == .models)
        #expect(w.models == [big.id])
        #expect(w.depth == .quick)
        #expect(w.topics.isEmpty)
        #expect(!w.customSetup)
        // A recommended model that isn't in the list ticks nothing.
        #expect(EvalWizard.start(models, recommended: "gone").models.isEmpty)
    }

    @Test func nextNeedsAModelAndWalksModelsHowPhoneSetupReady() {
        let none = EvalWizard.start(models, recommended: nil)
        #expect(!none.canNext)
        #expect(none.next() == none)
        var w = none.toggleModel(small.id)
        #expect(w.canNext)
        w = w.next(); #expect(w.step == .how)
        w = w.next(); #expect(w.step == .setup)
        w = w.next(); #expect(w.step == .ready)
        #expect(w.next() == w)
    }

    @Test func backStepsBackAndFromModelsLeavesTheWizard() throws {
        let w = EvalWizard.start(models, recommended: small.id).next().next()
        #expect(w.back()?.step == .how)
        #expect(w.back()?.back()?.step == .models)
        #expect(try #require(w.back()?.back()).back() == nil)
    }

    @Test func aTapTicksAndUnticksAModelAnUnknownIdDoesNothing() {
        let w = EvalWizard.start(models, recommended: small.id).toggleModel(llama.id)
        #expect(w.models == [small.id, llama.id])
        #expect(w.toggleModel(small.id).models == [llama.id])
        #expect(w.toggleModel("nope") == w)
    }

    @Test func topicsNoneIsAllATapAddsOrRemovesOneAllClearsThem() {
        let w = EvalWizard.start(models, recommended: small.id).toggleTopic("quick").toggleTopic("health")
        #expect(w.topics == ["quick", "health"])
        #expect(w.toggleTopic("quick").topics == ["health"])
        #expect(w.allTopics().topics.isEmpty)
    }

    @Test func customSetupStartsFromTheChatsSetupAsADraftAutoDropsIt() {
        let chat = EngineTweaks(threads: 4)
        let c = EvalWizard.start(models, recommended: small.id).custom(chat)
        #expect(c.customSetup)
        #expect(c.draft == chat)
        let edited = c.editDraft { var t = $0; t.contextTokens = 2048; return t }
        #expect(edited.draft == EngineTweaks(threads: 4, contextTokens: 2048))
        // Back to Auto and Custom again: the edited draft is kept for this wizard.
        let auto = edited.auto()
        #expect(!auto.customSetup)
        #expect(auto.setup == nil)
        #expect(auto.custom(chat).draft == edited.draft)
        #expect(edited.setup == edited.draft)
        // Editing on Auto changes nothing.
        #expect(auto.editDraft { var t = $0; t.threads = 1; return t } == auto)
    }

    @Test func thePlanRunsTheTickedModelsInTheListsOrderAtTheDepthOverTheTopics() throws {
        let w = EvalWizard.start(models, recommended: llama.id).toggleModel(small.id).setDepth(.medium).toggleTopic("quick")
        let p = try #require(w.plan(models, topicFiles: topics, sets: sets).plan)
        #expect(p.models == [small, llama])
        #expect(p.passes.map(\.key) == ["succinct", "detailed"])
        #expect(Set(p.topicOf.values) == ["quick"])
        // All topics: core first, as wizardPlan does.
        let all = try #require(w.allTopics().plan(models, topicFiles: topics, sets: sets).plan)
        #expect(all.topicOf[all.queries[0].id] == BenchPresets.core)
    }

    @Test func answersIsModelsTimesQuestionsTimesPasses() throws {
        let w = EvalWizard.start(models, recommended: small.id).toggleModel(big.id).setDepth(.medium).toggleTopic("quick")
        let p = try #require(w.plan(models, topicFiles: topics, sets: sets).plan)
        #expect(p.answers == 2 * p.queries.count * 2)
    }

    // CodeRabbit: a selection change kept the old plan until the replan finished, and run() takes any plan, so model A's
    // plan could run while B was ticked. A change to what runs drops the plan; Start waits for the new one.
    @Test func aPlanStandsOnlyForTheSameModelsDepthAndTopics() {
        let w = EvalWizard.start([ModelRef(id: "a", label: "A"), ModelRef(id: "b", label: "B")], recommended: "a")
        #expect(w.plansSameAs(w.next()))
        #expect(w.plansSameAs(w.custom(EngineTweaks())))
        #expect(!w.plansSameAs(w.toggleModel("b")))
        #expect(!w.plansSameAs(w.setDepth(BenchDepth.allCases.last { $0 != w.depth }!)))
        #expect(!w.plansSameAs(w.toggleTopic("quick")))
        #expect(!w.plansSameAs(nil))
    }

    // CodeRabbit: in Portuguese the How step showed a topic's titlePt and Ready its English title.
    @Test func aTopicsTitleFollowsTheAppsLanguage() {
        let t = BenchTopic(id: "research", version: 2, title: "Research", titlePt: "Pesquisa", questions: [])
        #expect(t.title(pt: true) == "Pesquisa")
        #expect(t.title(pt: false) == "Research")
        var cards = t
        cards.title = "Cards"
        cards.titlePt = nil
        #expect(cards.title(pt: true) == "Cards")
    }
}

/// Android's WizardFixes14Test (t9 0405, the wizard's fixes 1 to 4): its engine cases. The UI cases are in
/// `EvalWizardWiringTests`; the toast queue (fix 3) is Android's toasts, see there.
struct WizardFixes14Tests {
    private var sets: EvalSets { BenchPresetsTests.sets }
    private var topics: [String: BenchTopic] { BenchPresetsTests.topics }
    private let small = BenchPresetsTests.small
    private var ordered: [BenchTopic] { [topics["core"]!] + topics.keys.sorted().filter { $0 != "core" }.map { topics[$0]! } }

    private func planOf(_ depth: BenchDepth, _ ids: String...) throws -> BenchPlan {
        try #require(BenchPresets.wizardPlan([small], depth: depth, topicIds: ids, topics: topics, sets: sets).plan)
    }

    // 1. The running header named the first topic that has the question (core), not the one picked.
    @Test func theRunningHeaderNamesTheTopicTheRunPickedNotTheFirstOneThatHasTheQuestion() throws {
        let quick = try #require(topics["quick"])
        let shared = try #require(quick.questions.map(\.id).first { id in ordered.first { $0.question(id) != nil }?.id != "quick" },
                                  "a quick question is also in an earlier topic")
        let plan = try planOf(.quick, "quick")
        #expect(BenchPresets.topicFor(shared, plan: plan, topics: ordered)?.id == "quick")
        // Without a plan (a run by hand), the first topic that has it, as before.
        #expect(BenchPresets.topicFor(shared, plan: nil, topics: ordered)?.id == ordered.first { $0.question(shared) != nil }?.id)
        #expect(BenchPresets.topicFor("not-a-question", plan: plan, topics: ordered) == nil)
    }

    // 2. Complete looked the same as Medium: its Deep Research answers had no time.
    private func deepRow(_ model: String, _ ms: Double) -> JSONValue {
        .object(["modelId": .string(model), "path": "deep", "outcome": "success", "totalLatencyMs": .double(ms)])
    }

    @Test func completeTimesItsDeepResearchAnswersFromAnySavedRunThatHasThem() throws {
        let plan = try planOf(.complete, "research")
        let deep = plan.passQueries["deep"]?.count ?? 0
        #expect(deep > 0)
        let without = BenchPresets.estimate(plan, previousRows: nil)
        #expect(without.untimed == deep)
        let with = BenchPresets.estimate(plan, previousRows: nil, deepRows: [deepRow(small.id, 90_000), deepRow(small.id, 110_000)])
        #expect(with.untimed == 0)
        #expect(abs(with.seconds - (without.seconds + Double(deep) * 100)) < 0.001)
        // Another model's Deep Research rows don't time this one.
        #expect(BenchPresets.estimate(plan, previousRows: nil, deepRows: [deepRow("other-model", 50_000)]).untimed == deep)
    }

    // 4. Saved-run cards showed topic ids ("quick+health").
    @Test func aSavedRunNamesItsTopicsByTitle() {
        #expect(BenchPresets.topicTitles(["core", "quick", "health"], topics: topics, pt: false) == "Quick questions + Health and safety")
        #expect(BenchPresets.topicTitles(["gone-topic"], topics: topics, pt: false) == "gone-topic")
        #expect(BenchPresets.topicTitles(["core"], topics: topics, pt: false) == nil)
    }
}
