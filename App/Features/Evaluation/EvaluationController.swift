import BoarAnswer
import BoarCore
import BoarModels
import BoarRAG
import BoarRouting
import Foundation
import Observation

/// The Evaluation's state (port of android `EvaluationViewModel`, 2.2.0, BOAR-97; vaipraonde, 27 Nov: "start a new
/// evaluation or see saved runs ... first which models, then how to evaluate, then go"): the entry with every saved run
/// and its score, the wizard (models, depth and topics, the engine setup, ready), and a run with its result. Graded offline
/// as it runs, saved after each answer, exported as JSONL or CSV and shared as judge-ready traces. Also answers device
/// requests a connected computer leaves in `Documents/eval/requests/pending.json` (DeviceEvalRunner's polling), and shows
/// their progress here.
@MainActor
@Observable
final class EvaluationController {
    /// The installed models were read: New evaluation can open.
    private(set) var loaded = false
    private(set) var running = false
    private(set) var stopping = false
    private(set) var progress: EvalRunner.Progress?
    private(set) var rows: [JSONValue] = []
    private(set) var runId: String?
    private(set) var savedPath: String?
    private(set) var stopped = false
    var error: String?
    /// The device request being answered (started from a connected computer).
    private(set) var requestId: String?

    /// The topic files, the fixed 17 first, then in t9's order.
    private(set) var topics: [BenchTopic] = []
    /// What the wizard runs, and how long it should take (or the device request's preset while it runs).
    private(set) var plan: BenchPlan?
    private(set) var estimate: BenchPresets.Estimate?
    /// The answers expected in the run going now (or the one shown).
    private(set) var total = 0
    /// The scorecard of the run just made or opened.
    private(set) var scorecard: Scorecard.Card?
    /// Every run kept on the device, newest first.
    private(set) var saved: [RunMeta] = []
    /// The saved run shown, when one was opened from the list.
    private(set) var opened: RunMeta?
    /// The run's log lines, oldest first (BenchLog shows them newest first); and when the last one came.
    private(set) var log: [String] = []
    private(set) var lastLineAt: Date?

    /// A new evaluation's wizard while it is open (2.2.0, BOAR-97); `plan` and `estimate` follow it.
    private(set) var wizard: EvalWizard?
    /// The wizard's model cards: the installed models, the recommended one first.
    private(set) var wizardModels: [WizardModel] = []
    /// Each depth's answers and expected time for the wizard's models and topics (the How step's three cards).
    private(set) var depthPlans: [BenchDepth: DepthPlan] = [:]
    /// A run made from the wizard can run again as it was.
    private(set) var canRunAgain = false
    /// Each saved run's score (passed/checked) and trend against the run before it, for the entry's list (adam, Nov 28).
    private(set) var savedScores: [String: Scorecard.RunScore] = [:]
    /// The run's Custom engine setup, when the chat doesn't have it yet: "Use this setup in chat" (BOAR-82).
    private(set) var setupOffer: EngineTweaks?

    /// One model card in the wizard: its size on disk, and setup's "recommended" and "too heavy for this device".
    struct WizardModel: Equatable, Identifiable {
        let id: String
        let label: String
        let sizeBytes: Int64
        let recommended: Bool
        let heavy: Bool
    }

    struct DepthPlan: Equatable {
        let answers: Int
        let estimate: BenchPresets.Estimate
    }

    @ObservationIgnored let runner: EvalRunner
    @ObservationIgnored let services: BoarServices
    /// The chat is answering: an evaluation would fight it for the model and memory.
    @ObservationIgnored var chatBusy: @MainActor () -> Bool = { false }
    @ObservationIgnored private var polling: Task<Void, Never>?
    /// Plain names per model id ("Fast" + "Qwen2.5-1.5B-Instruct").
    @ObservationIgnored private var names: [String: EvalModelName] = [:]
    @ObservationIgnored private var evalSets: EvalSets?
    @ObservationIgnored private(set) var topicsById: [String: BenchTopic] = [:]
    @ObservationIgnored private var installed: [ModelRef] = []
    /// The wizard a run was started from, for Run again.
    @ObservationIgnored private var lastWizard: EvalWizard?
    /// Bumped by leave(): a saved run still loading when ✕ closes Evaluation is dropped, not shown on the next visit.
    @ObservationIgnored private var pageLoad = 0
    /// Keyed on the run's rows and the run it is compared with: deleting that one computes the trend again (CodeRabbit).
    private let scoreCache = RunScoreCache<Scorecard.RunScore>()
    /// The UI audit's made-up runs are shown: the saved list isn't read from the files.
    @ObservationIgnored private var showingDemo = false

    /// The topics in t9's order (0521 item 3), after the fixed 17.
    static let topicOrder = ["plugins", "problems", "howto", "research", "quick", "cards", "portuguese"]
    /// Log lines kept (BenchLog shows the last `BenchLog.max`).
    private static let logKept = 400

    init(services: BoarServices) {
        self.services = services
        runner = EvalRunner(services: services)
    }

    var appVersion: String { runner.appVersion }

    /// Per-model numbers of the shown results (the traces menu's models).
    var summary: EvalSummary { EvalSummary(rows: rows) }

    /// Each model's score v1 from the shown results, best first (android ScoreSection).
    var scores: [EvalScore.ModelScore] { EvalScore.scoreRun(json: rows) }

    /// The answers the run asks for (at least the answers shown).
    var expectedAnswers: Int { max(total, rows.count) }

    func load() {
        guard !loaded else { return }
        let models = runner.installedModels()
        installed = models
        for m in models {
            names[m.id] = EvalModelName(asset: services.catalog.byId(m.id), label: m.label)
        }
        if evalSets == nil { evalSets = try? runner.evalSets() }
        if topicsById.isEmpty {
            topicsById = runner.topics()
            topics = topicsById.values.sorted { a, b in
                (a.id == BenchPresets.core ? 0 : 1, Self.topicOrder.firstIndex(of: a.id) ?? 99, a.id)
                    < (b.id == BenchPresets.core ? 0 : 1, Self.topicOrder.firstIndex(of: b.id) ?? 99, b.id)
            }
        }
        loaded = true
        refreshSaved()
    }

    /// The plain name of a config ("Fast" · "Qwen2.5-1.5B-Instruct"); adaptive routing and unknown models keep their label.
    func name(configId: String, label: String) -> EvalModelName {
        if configId.hasPrefix("model:"), let n = names[String(configId.dropFirst("model:".count))] { return n }
        return EvalModelName(asset: nil, label: label)
    }

    func name(_ config: EvalConfig) -> EvalModelName { name(configId: config.id, label: config.label) }

    /// The installed models changed (a download or a removal).
    func reloadConfigs() {
        loaded = false
        load()
    }

    // MARK: the wizard

    /// New evaluation: the wizard over the installed models, the device's recommended one ticked (as setup picks it).
    func newEvaluation() {
        if running { return }
        load()
        let ram = DebugLaunch.ramBytes ?? services.totalRamBytes
        let answerModels = services.catalog.answerModels
        let rec = SetupModel.recommended(answerModels, totalRamBytes: ram)?.id
        let catalog = Dictionary(answerModels.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let cards = installed.map { m in
            let size = services.catalog.byId(m.id)?.sizeBytes ?? 0
            // A model setup doesn't know (bench-only, discovered) is heavy past a quarter of the RAM, as setup's rule.
            let heavy = catalog[m.id].map { SetupModel.heavyForPhone($0, totalRamBytes: ram) } ?? (ram > 0 && size > ram / 4)
            return WizardModel(id: m.id, label: m.label, sizeBytes: size, recommended: m.id == rec, heavy: heavy)
        }
        // The recommended one first, the others in their order.
        wizardModels = cards.filter(\.recommended) + cards.filter { !$0.recommended }
        wizard = EvalWizard.start(wizardModels.map { ModelRef(id: $0.id, label: $0.label) }, recommended: rec)
        plan = nil
        estimate = nil
        opened = nil
        rows = []
        runId = nil
        scorecard = nil
        error = nil
        setupOffer = nil
        replanWizard()
    }

    /// One change to the wizard; a change to nil (Back on Models) closes it.
    func wizard(_ change: (EvalWizard) -> EvalWizard?) {
        guard let before = wizard else { return }
        if running { return }
        let after = change(before)
        // A change to what runs drops the plan until replanWizard() makes the new one: Start (and run()) need a plan, so
        // the old selection's plan can't run while the new one is on screen (CodeRabbit).
        let same = after?.plansSameAs(before) ?? false
        wizard = after
        if !same {
            plan = nil
            estimate = nil
        }
        if after != nil && !same { replanWizard() }
    }

    /// Phone setup › Custom: a draft that starts from the chat's setup (BOAR-82); the chat's own is not changed.
    func wizardCustom() { wizard { $0.custom(services.settings.engineTweaks) } }

    /// The wizard's plan and expected time: the last run at the same level on this device, else typical timings.
    private func replanWizard() {
        guard let w = wizard, let sets = evalSets else { return }
        let order = wizardModels.map { ModelRef(id: $0.id, label: $0.label) }
        let topics = topicsById
        let store = runner.store
        let active = runner.activeRunId
        Task {
            // Every meta and a whole JSONL or two are read off the main actor.
            let found = await Task.detached(priority: .userInitiated) { () -> (BenchPresets.Planned, BenchPresets.Estimate?, [BenchDepth: DepthPlan]) in
                func last(_ level: BenchLevel) -> [JSONValue]? { store.lastOfLevel(level.id).map { store.rows($0.runId) } }
                let planned = w.plan(order, topicFiles: topics, sets: sets)
                let previous = last(w.depth.level)
                let deep = Self.lastDeepRows(store, active: active)
                var depths: [BenchDepth: DepthPlan] = [:]
                for d in BenchDepth.allCases {
                    guard let p = w.setDepth(d).plan(order, topicFiles: topics, sets: sets).plan else { continue }
                    let prev = d == w.depth ? previous : last(d.level)
                    depths[d] = DepthPlan(answers: p.answers, estimate: BenchPresets.estimate(p, previousRows: prev, deepRows: deep))
                }
                return (planned, planned.plan.map { BenchPresets.estimate($0, previousRows: previous, deepRows: deep) }, depths)
            }.value
            // A later change replans again: a plan for a choice no longer on screen is dropped.
            guard w.plansSameAs(wizard) else { return }
            let (planned, est, depths) = found
            plan = planned.plan
            estimate = est
            depthPlans = depths
            error = w.models.isEmpty ? nil : planned.error
        }
    }

    /// The Deep Research rows of the newest saved run that has any: they time Complete's Deep Research (t9 0405, item 2).
    nonisolated private static func lastDeepRows(_ store: SavedRunStore, active: String?) -> [JSONValue]? {
        store.list(active: active).first { $0.state == RunMeta.stateDone && $0.passes.contains(BenchPass.pathDeep) }
            .map { run in store.rows(run.runId).filter { BenchPresets.passKey($0) == BenchPass.pathDeep } }
    }

    // MARK: saved runs

    /// Runs started from a connected computer since the page was last open show up too; then each run's score.
    func refreshSaved() {
        let store = runner.store
        let active = runner.activeRunId
        let topics = topicsById
        let scoreCache = scoreCache
        Task {
            let list = await Task.detached(priority: .utility) { store.list(active: active) }.value
            guard !showingDemo else { return }
            saved = list
            // Read once per run and its row count (a finished run doesn't change).
            let scores = await Task.detached(priority: .utility) { Self.scores(list, store: store, topics: topics, scoreCache: scoreCache) }.value
            if !showingDemo { savedScores = scores }
        }
    }

    nonisolated private static func scores(_ list: [RunMeta], store: SavedRunStore, topics: [String: BenchTopic],
                                           scoreCache: RunScoreCache<Scorecard.RunScore>) -> [String: Scorecard.RunScore] {
        var out: [String: Scorecard.RunScore] = [:]
        for run in list where run.state != RunMeta.stateRunning {
            let previous = store.previous(run, all: list)
            out[run.runId] = scoreCache.get(run, previous: previous) {
                let prev = previous.map { p in Scorecard.of(store.rows(p.runId), topics: topics) }
                return Scorecard.runScore(Scorecard.of(store.rows(run.runId), topics: topics), previous: prev)
            }
        }
        return out
    }

    /// Shows a saved run as right after it ran: its rows and its scorecard against the run before it.
    func open(_ runId: String) {
        guard !running else { return }
        let load = pageLoad
        let store = runner.store
        let active = runner.activeRunId
        let topics = topicsById
        Task {
            let found = await Task.detached(priority: .userInitiated) { () -> (RunMeta, [JSONValue], Scorecard.Card, [RunMeta])? in
                let all = store.list(active: active)
                guard let meta = all.first(where: { $0.runId == runId }) else { return nil }
                let rows = store.rows(runId)
                let previous = store.previous(meta, all: all).map { store.rows($0.runId) }
                return (meta, rows, Scorecard.of(rows, topics: topics, previous: previous), all)
            }.value
            // A close (✕) since it was asked drops it: it can't come back on the next visit.
            guard pageLoad == load, let (meta, rows, card, all) = found, !running else { return }
            canRunAgain = false
            opened = meta
            self.rows = rows
            self.runId = runId
            savedPath = "Documents/eval/\(runId).jsonl"
            stopped = meta.state == RunMeta.stateStopped
            scorecard = card
            total = rows.count
            error = nil
            saved = all
            setupOffer = SetupForChat.offer(run: meta.tweaks, chat: services.settings.engineTweaks)
        }
    }

    /// ✕: out of Evaluation from any page (adam, 2 Dec). The wizard and an opened run close, so it opens on its home next
    /// time; never while a run goes.
    func leave() {
        if running { return }
        pageLoad += 1
        wizard = nil
        closeOpened()
    }

    func closeOpened() {
        opened = nil
        rows = []
        runId = nil
        savedPath = nil
        scorecard = nil
        stopped = false
        setupOffer = nil
    }

    /// "Use this setup in chat": the run's Custom setup becomes the chat's; the model reloads with it on the next answer.
    func useSetupInChat() {
        guard let t = setupOffer else { return }
        services.settings.engineTweaks = t
        // Boar Avatars: a tweak set to anything but Auto, as Engine Tweaks counts it.
        if !t.isAuto { services.vault.record { $0.tweaksChanged = true } }
        services.reloadForTweaks()
        setupOffer = nil
    }

    /// Deletes a saved run (after the screen's confirmation); never the one going now.
    func delete(_ runId: String) {
        guard runner.activeRunId != runId else { return }
        runner.store.delete(runId)
        if self.runId == runId { closeOpened() }
        refreshSaved()
    }

    // MARK: running

    /// Start: the wizard's plan, with its setup (Auto, or Custom for this run only).
    func run() {
        guard let w = wizard, let plan, !running, !chatBusy(), !plan.models.isEmpty else { return }
        // Started from the wizard: it closes, and is kept for Run again.
        lastWizard = w
        let runSetup = w.setup
        wizard = nil
        canRunAgain = true
        setupOffer = nil
        let configs = plan.models.map { EvalConfig.model(modelId: $0.id, label: $0.label) }
        start(configs, plan.queries, requestId: nil, plan: plan, tweaks: runSetup) { [weak self] result, _ in
            guard let self, result != nil else { return }
            setupOffer = SetupForChat.offer(run: runSetup, chat: services.settings.engineTweaks)
        }
    }

    /// Run again: the wizard as it was started, on its Ready step.
    func runAgain() {
        guard var w = lastWizard, !running else { return }
        w.step = .ready
        wizard = w
        plan = nil
        estimate = nil
        opened = nil
        replanWizard()
    }

    func stop() {
        stopping = true
        runner.stop()
    }

    /// The plugins that answer in a run: a topic's (the plugins topic), else the ones switched on in the app (android
    /// `DeviceEvalRunner.setLabs`). A topic's lab this build leaves out is skipped; its questions then fail their rule.
    static func runLabs(_ ids: [String]?) -> EvalRunner.RunLabs {
        let all = Labs.shared
        guard let ids else {
            return EvalRunner.RunLabs(tools: all.activeTools, checks: all.activeChecks, ids: nil, active: Set(all.active.map(\.id)))
        }
        // "staged" in a topic's labs asked for Staged answers on Android, core since Nov 12: not a lab.
        let labs = ids.filter { $0 != "staged" }.compactMap { all.byId($0) }
        let tools = labs.enumerated()
            .sorted { (LabTools.slotRank($0.element.id), $0.offset) < (LabTools.slotRank($1.element.id), $1.offset) }
            .compactMap(\.element.answerTool)
        return EvalRunner.RunLabs(tools: tools, checks: labs.compactMap(\.answerCheck), ids: labs.map(\.id), active: Set(labs.map(\.id)))
    }

    private func say(_ line: String) {
        log.append(line)
        if log.count > Self.logKept { log.removeFirst(log.count - Self.logKept) }
        lastLineAt = Date()
    }

    private func start(_ configs: [EvalConfig], _ queries: [EvalQuery], requestId: String?, plan: BenchPlan?, tweaks: EngineTweaks? = nil,
                       searchOnly: Bool = false, searchArm: String? = nil, onDone: (@MainActor (EvalRunner.RunResult?, Error?) -> Void)? = nil) {
        running = true
        total = plan?.answers ?? configs.count * queries.count
        stopping = false
        rows = []
        runId = nil
        savedPath = nil
        stopped = false
        error = nil
        opened = nil
        scorecard = nil
        log = []
        lastLineAt = nil
        self.plan = plan
        self.requestId = requestId
        if requestId != nil {
            // A computer's request shows its run here: an open wizard closes, and Run again is the wizard's only.
            wizard = nil
            canRunAgain = false
            setupOffer = nil
        }
        // A long run with the phone on the desk: the screen stays on (keepScreenOn).
        Platform.keepAwake(true)
        let runner = runner
        let services = services
        let labs = Self.runLabs(plan?.labs)
        let info = EvalRunner.RunInfo(source: requestId == nil ? "app" : "request", requestId: requestId, plan: plan, topics: topicsById, tweaks: tweaks)
        let topics = topicsById
        Task {
            var result: EvalRunner.RunResult?
            var failure: Error?
            do {
                // The chat's answer and its queue stop first; still answering after the wait: the run doesn't start.
                guard await services.answers.stopAndWait() else { throw EvalError.answerStillWritten }
                // One model in memory at a time: the chat's is reloaded on its next message.
                await services.host.unload()
                result = try await Task.detached(priority: .userInitiated) {
                    try await runner.runConfigs(configs, queries, info: info, labs: labs, searchOnly: searchOnly, searchArm: searchArm,
                                                onStart: { _ in Task { @MainActor in self.refreshSaved() } },
                                                onProgress: { p in Task { @MainActor in self.progress = p } },
                                                onRow: { row in Task { @MainActor in self.rows.append(row) } },
                                                say: { line in Task { @MainActor in self.say(line) } })
                }.value
                if let result {
                    runId = result.runId
                    savedPath = "Documents/eval/\(result.file.lastPathComponent)"
                    stopped = result.stopped
                    rows = result.rows
                    scorecard = result.scorecard ?? Scorecard.of(result.rows, topics: topics)
                    // Boar Avatars: a run from the Evaluation screen that finished (android EvaluationViewModel.run); a
                    // bench request is Android's BenchActivity, which doesn't count.
                    if requestId == nil && !result.stopped { services.vault.record { $0.evalRuns += 1 } }
                }
            } catch {
                failure = error
                self.error = error.localizedDescription
            }
            onDone?(result, failure)
            running = false
            stopping = false
            progress = nil
            Platform.keepAwake(false)
            refreshSaved()
        }
    }

    // MARK: export

    /// EvalTrace v1 for one model, the files `harness/judge.mjs` and `scorers/score.py` read (one system per file). A run
    /// with several passes (Succinct, Detailed and Deep Research) gets one file per pass, so each file is one system; the
    /// pass is `BenchPresets.passKey`.
    func traceFiles(configId: String) -> [TraceFile] {
        guard let runId else { return [] }
        let rows = rows.filter { $0["configId"]?.stringValue == configId }
        let ctx = EvalTraceExport.Context(appVersion: runner.appVersion, build: runner.build, host: EvalHost.description,
                                          ramBytes: DebugLaunch.ramBytes ?? services.totalRamBytes)
        let slug = configId.replacing("model:", with: "").replacing(/[^A-Za-z0-9._-]/, with: "-")
        var order: [String] = []
        let byPass = Dictionary(grouping: rows) { row in
            let key = BenchPresets.passKey(row)
            if !order.contains(key) { order.append(key) }
            return key
        }
        guard order.count > 1 else {
            return [TraceFile(pass: nil, file: ExportedFile(filename: "\(runId).\(slug).traces.jsonl") {
                Data(EvalTraceExport.jsonl(rows, configId: configId, ctx).utf8)
            })]
        }
        return order.map { key in
            let passRows = byPass[key] ?? []
            return TraceFile(pass: key, file: ExportedFile(filename: "\(runId).\(slug).\(key).traces.jsonl") {
                Data(EvalTraceExport.jsonl(passRows, configId: configId, ctx).utf8)
            })
        }
    }

    struct TraceFile: Identifiable {
        let pass: String?
        let file: ExportedFile
        var id: String { file.filename }
    }

    /// The results as JSONL or CSV for Save as (exportEvalResults; adam, 27 Nov: saved on the device, not shared): a run
    /// just made or one opened from the list, named "boar-eval-2026-11-30-1939.jsonl" in the device's time (adam, 30 Nov).
    func exportDocument(jsonl: Bool) -> EvalExportDocument? {
        guard runId != nil else { return nil }
        return EvalExportDocument(data: Data((jsonl ? EvalExport.jsonl(rows) : EvalExport.csv(rows)).utf8), jsonl: jsonl)
    }

    func exportName(jsonl: Bool) -> String { ExportName.of(runId, jsonl ? "jsonl" : "csv") }

    // MARK: device requests

    /// Checks for a request every 2 s while BOAR is in the foreground (debug builds always, release builds while the
    /// Evaluation screen is open).
    func startPolling() {
        guard polling == nil else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                self?.pollOnce()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stopPolling() {
        polling?.cancel()
        polling = nil
    }

    private func pollOnce() {
        guard !running, !chatBusy(), let text = runner.takePending() else { return }
        let runner = runner
        let request: EvalRequest
        do {
            request = try DeviceEval.parseRequest(text)
        } catch {
            let message = (error as? EvalRequestError)?.message ?? error.localizedDescription
            runner.writeStatus(DeviceEval.requestId(of: text), [("state", "failed"), ("error", .string("invalid request: \(message)"))])
            return
        }
        let installed = runner.installedModels()
        let installedIds = JSONValue(strings: installed.map(\.id))
        if request.pipeline == "answer" {
            runner.writeStatus(request.requestId, [("state", "failed"), ("error", "this native build runs the legacy pipeline only"), ("installedModels", installedIds)])
            return
        }
        let sets = (try? runner.evalSets()) ?? EvalSets(evalSet: [], extraSets: [])
        // A request may also name bench v0.1 ids or categories.
        let bench = (try? BenchFile.bundled().queries) ?? []
        switch DeviceEval.resolve(request, installed: installed, evalSet: sets.evalSet, adaptiveLabel: EvalRunner.adaptiveLabel,
                                  extraSets: sets.extraSets + bench) {
        case .err(let message):
            runner.writeStatus(request.requestId, [("state", "failed"), ("error", .string(message)), ("installedModels", installedIds)])
        case .ok(let resolvedConfigs, let resolvedQueries):
            // A preset (adam, Nov 14): its level's models (or the request's), styles and passes, its topics' questions and labs.
            var plan: BenchPlan?
            if let preset = request.preset {
                let own = request.models?.isEmpty == false
                    ? resolvedConfigs.compactMap { c -> ModelRef? in if case .model(let id, let label) = c { ModelRef(id: id, label: label) } else { nil } }
                    : nil
                let topics = topicsById.isEmpty ? runner.topics() : topicsById
                switch BenchPresets.plan(preset, installed: installed, topics: topics, sets: sets, models: own) {
                case .err(let message):
                    runner.writeStatus(request.requestId, [("state", "failed"), ("error", .string(message)), ("installedModels", installedIds)])
                    return
                case .ok(let p): plan = p
                }
            }
            let configs = plan?.models.map { EvalConfig.model(modelId: $0.id, label: $0.label) } ?? resolvedConfigs
            let queries = plan?.queries ?? resolvedQueries
            let ids = JSONValue(strings: configs.map(\.id))
            let total = JSONValue(plan?.answers ?? configs.count * queries.count)
            let presetName = plan.map { JSONValue.string($0.preset.name) }
            runner.writeStatus(request.requestId, [("state", "accepted"), ("configs", ids), ("total", total), ("completed", 0), ("installedModels", installedIds),
                                                   ("preset", presetName)])
            let rid = request.requestId
            // The language arm for this run only (t9 0420), back to what users get when it ends.
            AnswerLanguage.arm = request.languageArm ?? 1
            start(configs, queries, requestId: rid, plan: plan, searchOnly: request.searchOnly == true, searchArm: request.searchArm) { result, error in
                AnswerLanguage.arm = 1
                if let result {
                    runner.writeStatus(rid, [("state", "done"), ("configs", ids), ("total", total), ("completed", JSONValue(result.rows.count)),
                                             ("runId", .string(result.runId)), ("resultPath", .string("Documents/eval/\(result.runId).jsonl")),
                                             ("scorecardPath", .string("Documents/eval/\(result.runId).scorecard.txt")), ("preset", presetName),
                                             ("stopped", .bool(result.stopped)), ("installedModels", installedIds)])
                } else {
                    runner.writeStatus(rid, [("state", "failed"), ("configs", ids), ("total", total), ("completed", JSONValue(self.rows.count)),
                                             ("error", .string(error?.localizedDescription ?? "failed")), ("installedModels", installedIds)])
                }
            }
            // Progress lines while it runs.
            Task { [weak self] in
                while true {
                    guard let self, self.running, self.requestId == rid else { return }
                    if let p = self.progress {
                        runner.writeStatus(rid, [("state", "running"), ("configs", ids), ("total", total), ("completed", JSONValue(self.rows.count)),
                                                 ("current", .string("\(p.config.id) / \(p.query.id)")), ("installedModels", installedIds),
                                                 ("runId", runner.activeRunId.map(JSONValue.string))])
                    }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }
    }

    #if DEBUG
    /// The UI audit's made-up model and runs (EvalDemo), no model needed.
    private func debugDemo() -> (plan: BenchPlan, demo: (runId: String, rows: [JSONValue], previous: [JSONValue], saved: [RunMeta]))? {
        showingDemo = true
        load()
        let small = ModelRef(id: BenchPresets.smallModel, label: "Qwen3-1.7B (Q4_K_M)")
        installed = [small]
        names[small.id] = EvalModelName(asset: services.catalog.byId(small.id), label: small.label)
        guard let sets = evalSets,
              let plan = BenchPresets.plan(BenchPreset(.fast, ["plugins"]), installed: installed, topics: topicsById, sets: sets).plan else { return nil }
        return (plan, EvalDemo.preset(plan, topics: topicsById, appVersion: appVersion))
    }

    /// `-uiDemo -uiScreen evaluation`: the entry with saved runs and their scores.
    func debugShowDemo() {
        guard !running, saved.isEmpty, let (_, demo) = debugDemo() else { return }
        saved = demo.saved
        let before = Scorecard.of(demo.previous, topics: topicsById)
        savedScores = [demo.saved[0].runId: Scorecard.runScore(Scorecard.of(demo.rows, topics: topicsById), previous: before),
                       demo.saved[1].runId: Scorecard.runScore(before)]
    }

    /// `-uiDemo -uiScreen evaluation-preset`: a finished Fast · plugins run with its scorecard against the run before, its
    /// Custom setup offered to the chat (EvalDemo.preset).
    func debugShowPresetDemo() {
        guard !running, rows.isEmpty, let (plan, demo) = debugDemo() else { return }
        self.plan = plan
        rows = demo.rows
        runId = demo.runId
        savedPath = "Documents/eval/\(demo.runId).jsonl"
        total = plan.answers
        scorecard = Scorecard.of(demo.rows, topics: topicsById, previous: demo.previous)
        saved = demo.saved
        canRunAgain = true
        setupOffer = TweakPreset.forage.applyTo(EngineTweaks())
    }

    /// `-uiDemo -uiScreen evaluation-wizard`: New evaluation over the made-up model.
    func debugShowWizard() {
        guard !running, wizard == nil, debugDemo() != nil else { return }
        newEvaluation()
    }
    #endif
}

private enum EvalError: LocalizedError {
    case answerStillWritten

    var errorDescription: String? { "an answer is still being written" }
}
