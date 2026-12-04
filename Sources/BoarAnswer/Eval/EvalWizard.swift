import BoarCore
import Foundation

/// The Evaluation wizard's state (android engine/eval `EvalWizard.kt`, 2.2.0, BOAR-97; vaipraonde, 27 Nov: "first which
/// models, then how to evaluate, then go"). Plain and immutable, so tests drive it without the UI: Models → How → Phone
/// setup → Ready.
///
/// - `models`: the ticked model ids; the plan runs them in the step's list order.
/// - `depth` and `topics` (none ticked is All).
/// - `customSetup`: Auto (the chat's setup, untouched) or Custom, a `draft` of the engine setup for this run only
///   (BOAR-82). The draft outlives a switch back to Auto, so Custom again shows what was edited.
public struct EvalWizard: Sendable, Equatable {
    public enum Step: Int, Sendable, CaseIterable, Equatable {
        case models, how, setup, ready

        /// "models", "how", "setup", "ready".
        public var key: String { String(describing: self) }
    }

    public var step: Step = .models
    public var available: [String] = []
    public var models: Set<String> = []
    public var depth: BenchDepth = .quick
    public var topics: Set<String> = []
    public var customSetup = false
    public var draft: EngineTweaks?

    public init(step: Step = .models, available: [String] = [], models: Set<String> = [], depth: BenchDepth = .quick, topics: Set<String> = [],
                customSetup: Bool = false, draft: EngineTweaks? = nil) {
        self.step = step; self.available = available; self.models = models; self.depth = depth; self.topics = topics
        self.customSetup = customSetup; self.draft = draft
    }

    /// Only Models can hold the wizard back: a run needs a model.
    public var canNext: Bool { step != .ready && (step != .models || !models.isEmpty) }

    public func next() -> EvalWizard {
        guard canNext, let n = Step(rawValue: step.rawValue + 1) else { return self }
        var w = self
        w.step = n
        return w
    }

    /// The step before, or nil from Models: Back leaves the wizard.
    public func back() -> EvalWizard? {
        guard let b = Step(rawValue: step.rawValue - 1) else { return nil }
        var w = self
        w.step = b
        return w
    }

    public func toggleModel(_ id: String) -> EvalWizard {
        guard available.contains(id) else { return self }
        var w = self
        if w.models.contains(id) { w.models.remove(id) } else { w.models.insert(id) }
        return w
    }

    public func setDepth(_ d: BenchDepth) -> EvalWizard {
        var w = self
        w.depth = d
        return w
    }

    public func toggleTopic(_ id: String) -> EvalWizard {
        var w = self
        if w.topics.contains(id) { w.topics.remove(id) } else { w.topics.insert(id) }
        return w
    }

    public func allTopics() -> EvalWizard {
        var w = self
        w.topics = []
        return w
    }

    /// Custom: the draft starts from `chat`, the chat's setup, unless one was already edited in this wizard.
    public func custom(_ chat: EngineTweaks) -> EvalWizard {
        var w = self
        w.customSetup = true
        w.draft = draft ?? chat
        return w
    }

    public func auto() -> EvalWizard {
        var w = self
        w.customSetup = false
        return w
    }

    public func editDraft(_ change: (EngineTweaks) -> EngineTweaks) -> EvalWizard {
        guard customSetup, let draft else { return self }
        var w = self
        w.draft = change(draft)
        return w
    }

    /// The setup this run uses: the draft on Custom; nil on Auto (the chat's own).
    public var setup: EngineTweaks? { customSetup ? draft : nil }

    /// `other` plans the same run: the same models, depth and topics (the step and the setup don't change the plan). A plan
    /// made for a wizard that doesn't plan the same is not the one on screen, so Start waits for the new one (CodeRabbit).
    public func plansSameAs(_ other: EvalWizard?) -> Bool {
        guard let other else { return false }
        return models == other.models && depth == other.depth && topics == other.topics
    }

    /// The run's plan: the ticked models from `all` in its order, the depth, the ticked topics in the topic files' order
    /// (by id, as android's file listing).
    public func plan(_ all: [ModelRef], topicFiles: [String: BenchTopic], sets: EvalSets, labs: [String]? = nil) -> BenchPresets.Planned {
        BenchPresets.wizardPlan(all.filter { models.contains($0.id) }, depth: depth, topicIds: topicFiles.keys.sorted().filter { topics.contains($0) },
                                topics: topicFiles, sets: sets, labs: labs)
    }

    /// A new wizard over `all`, with `recommended` (the device's pick, as setup's) ticked when it is in the list.
    public static func start(_ all: [ModelRef], recommended: String?) -> EvalWizard {
        let ids = all.map(\.id)
        return EvalWizard(available: ids, models: recommended.flatMap { ids.contains($0) ? [$0] : nil } ?? [])
    }
}
