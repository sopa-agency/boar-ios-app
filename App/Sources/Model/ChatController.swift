import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import BoarRAG
import BoarRouting
import Foundation
import Observation
import Synchronization

/// The chat (port of android `ChatViewModel`, itself ChatScreen.tsx's send flow): Deep Research when it's on, adaptive
/// routing when that's on, the default answer path otherwise. The answer streams into its message; both turns are saved
/// with the answer's sources and receipt. Stop cancels the generation in flight and the stages after it.
@MainActor
@Observable
final class ChatController {
    /// Messages sent verbatim as history (ChatScreen.tsx VERBATIM_MESSAGE_COUNT).
    static let verbatimMessageCount = 6

    private(set) var sessionId: String?
    private(set) var messages: [ChatItem] = []
    private(set) var answeringId: String?
    private(set) var activity: ChatActivity?
    private(set) var liveTokPerSec: Double?
    /// The last finished answer's speed (drawer footer).
    private(set) var lastTokPerSec: Double?
    private(set) var modelLabel: String?
    private(set) var noModel = false
    private(set) var technicalDetails = false
    private(set) var loadingModel = false
    private(set) var personalityId: String
    private(set) var stopping = false
    private(set) var suggestions: [String] = []
    private(set) var deepResearch = false
    private(set) var researchBannerHidden = false
    var error: String?
    /// CR-2, shown once: the model that closed the app and the one answering instead.
    var loadCrash: LoadGuard.Crash?
    /// A short message over the chat (Toast.tsx): the new tone, a reused question.
    var toast: String?

    @ObservationIgnored let services: BoarServices
    /// Called after a session is created, renamed by the model, or pruned (the sidebar reloads).
    @ObservationIgnored var onSessionsChanged: (@MainActor () -> Void)?
    @ObservationIgnored private var job: Task<Void, Never>?
    /// A chat title or summary still being written; a new question stops it (one model, one generation).
    @ObservationIgnored private var background: Task<Void, Never>?
    @ObservationIgnored private let stopFlag = StopFlag()

    init(services: BoarServices) {
        self.services = services
        personalityId = services.settings.personalityId ?? services.personalities.defaultId
        deepResearch = services.settings.deepResearchMode
        technicalDetails = services.settings.showLiveStats
        researchBannerHidden = services.settings.researchBannerHidden
        refreshModel()
    }

    var isAnswering: Bool { answeringId != nil }

    // MARK: settings the chat shows

    /// The styles the tone sheet offers: "custom" only when a custom prompt is written.
    var tones: [Personality] {
        let custom = !(services.settings.customSystemPrompt ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return services.personalities.personalities.filter { $0.id != "custom" || custom }
    }

    var currentTone: Personality { services.personalities.get(personalityId) }

    func setTone(_ id: String) {
        services.settings.personalityId = id
        personalityId = id
        toast = String(localized: "Answers will be \(services.personalities.get(id).label)")
    }

    /// Deep Research as a bindable value (the answer-style sheet's toggle); writes go through `setDeepResearch`.
    var deepResearchEnabled: Bool {
        get { deepResearch }
        set { setDeepResearch(newValue) }
    }

    func setDeepResearch(_ on: Bool) {
        services.settings.deepResearchMode = on
        deepResearch = on
    }

    func hideResearchBanner() {
        services.settings.researchBannerHidden = true
        researchBannerHidden = true
    }

    /// Back from settings: the tone, Deep Research and model may have changed.
    func refreshSettings() async {
        personalityId = services.settings.personalityId ?? services.personalities.defaultId
        deepResearch = services.settings.deepResearchMode
        technicalDetails = services.settings.showLiveStats
        researchBannerHidden = services.settings.researchBannerHidden
        refreshModel()
        // The open chat was erased (Clear all chat history, a forgotten PIN): start a new one.
        if let open = sessionId {
            let exists = (try? await services.background { try $0.chats.listSessions().contains { $0.id == open } }) ?? true
            if !exists { newChat() }
        }
    }

    /// After setup or a model change: the answering model's name, or that there's none.
    func refreshModel() {
        let m = services.answerModel()
        if services.backend == .apple && AppleModelAvailability.current.isAvailable {
            modelLabel = String(localized: "Apple on-device model")
            noModel = false
        } else {
            modelLabel = m.map { shortModelLabel($0.label) }
            noModel = m == nil
        }
        let installed = services.catalog.corpusCatalog.filter(services.isPresent).map(\.id)
        suggestions = services.suggestions.forModel(m?.id, language: "en", installed: installed)
    }

    /// Loads the model when the chat opens, so the first answer doesn't wait for it.
    func preload() {
        guard services.activeModel() != nil || services.backend == .apple, !loadingModel else { return }
        loadingModel = true
        let services = services
        Task {
            _ = await services.activeSession()
            let crash = services.loadGuard.consume()
            self.loadingModel = false
            self.loadCrash = crash
            if crash != nil { self.refreshModel() }
        }
    }

    // MARK: sessions

    func newChat() {
        guard job == nil else { return }
        sessionId = nil
        messages = []
        error = nil
    }

    func openSession(_ id: String) {
        guard job == nil, id != sessionId else { return }
        Task {
            let records = (try? await services.background { try $0.chats.messages(sessionId: id) }) ?? []
            self.messages = records.map { r in
                ChatItem(id: r.id, role: r.role, text: r.text, sources: MessageMeta.sources(r.meta), feedback: r.feedback, receipt: MessageMeta.receipt(r.meta))
            }
            self.sessionId = id
            self.error = nil
        }
    }

    /// The chat and its messages; the open one becomes a new chat. Not the chat still being answered.
    func deleteSession(_ id: String) async {
        if job != nil && sessionId == id { return }
        _ = try? await services.background { try $0.chats.deleteSession(sessionId: id) }
        if sessionId == id { newChat() }
        onSessionsChanged?()
    }

    func renameSession(_ id: String, to title: String) async {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        _ = try? await services.background { try $0.chats.setTitle(sessionId: id, title: t) }
        onSessionsChanged?()
    }

    func rate(_ messageId: String, _ rating: String) {
        guard let i = messages.firstIndex(where: { $0.id == messageId }) else { return }
        let next = messages[i].feedback == rating ? nil : rating
        messages[i].feedback = next
        Task { _ = try? await services.background { try $0.chats.setFeedback(messageId: messageId, rating: next) } }
    }

    // MARK: answering

    func stop() {
        stopFlag.set(true)
        if answeringId != nil { stopping = true }
        services.host.cancel()
    }

    func send(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, job == nil else { return }
        stopFlag.set(false)
        job = Task {
            await self.answer(q)
            self.job = nil
        }
    }

    private enum Event: Sendable {
        case piece(String)
        case activity(ChatActivity)
    }

    private func answer(_ q: String) async {
        await stopBackground()
        let services = services
        let settings = services.settings
        let isNewSession = sessionId == nil
        let prior = messages.filter { !$0.text.isEmpty }
        let sid: String
        do {
            if let open = sessionId {
                sid = open
            } else {
                // The question stands in as the title until the model writes one.
                sid = try await services.background { s in
                    let created = try s.chats.createSession()
                    try s.chats.setTitle(sessionId: created.id, title: String(q.prefix(60)))
                    return created.id
                }
            }
        } catch {
            self.error = error.localizedDescription
            return
        }
        let userId = services.chats.newId()
        let answerId = services.chats.newId()
        _ = try? await services.background { try $0.chats.addMessage(sessionId: sid, role: "user", text: q, id: userId) }
        sessionId = sid
        error = nil
        answeringId = answerId
        activity = .retrieving
        liveTokPerSec = nil
        messages += [ChatItem(id: userId, role: "user", text: q), ChatItem(id: answerId, role: "assistant", text: "")]
        if isNewSession { onSessionsChanged?() }

        let (systemPrompt, styleReminder) = services.personalities.promptFor(settings.personalityId, customPrompt: settings.customSystemPrompt)
        let summary = try? await services.background { try $0.chats.listSessions().first { $0.id == sid }?.summary }
        // Within a token budget: earlier answers cut to their opening sentences (HistoryBudget).
        let turns = prior.suffix(Self.verbatimMessageCount).map { ConversationTurn(role: $0.role, text: $0.isUser ? $0.text : AnswerText.stripThinking($0.text)) }
        let history = ConversationHistory(summary: summary ?? nil, turns: HistoryBudget.budget(Array(turns)))
        let tweaks = settings.engineTweaks

        let clock = ContinuousClock()
        let startAt = clock.now
        var firstAt: ContinuousClock.Instant?
        var tokens = 0
        var text = ""
        var sources: [Chunk] = []
        var metrics: GenerationMetrics?
        var retrievalMs: Double?
        var timedOut = false
        var loadMs: Double?

        func onPiece(_ piece: String) {
            tokens += 1
            let now = clock.now
            if firstAt == nil { firstAt = now }
            text += piece
            let elapsed = Self.seconds(firstAt!.duration(to: now))
            if elapsed > 0.5 { liveTokPerSec = Double(tokens) / elapsed }
            activity = .generating
            if let i = messages.lastIndex(where: { $0.id == answerId }) { messages[i].text = text }
        }

        do {
            if services.host.current == nil { activity = .loadingModel }
            guard let session = await services.activeSession() else {
                noModel = true
                throw ChatError.noModel
            }
            loadMs = services.host.lastLoadMs
            activity = .retrieving
            let maxTokens = settings.answerTokens(openedContext: session.capabilities.contextTokens ?? services.host.openedContext)
            if deepResearch || settings.adaptiveRoutingEnabled {
                let (events, sink) = AsyncStream<Event>.makeStream()
                let stop = stopFlag
                let deep = deepResearch
                let work = Task.detached { () throws -> ([Chunk], Bool) in
                    defer { sink.finish() }
                    if deep {
                        let r = try await DeepResearch(generator: SessionEngine(session, enableThinking: tweaks.thinkingEnabled), retriever: services.retriever, tweaks: tweaks)
                            .run(q, systemPrompt: systemPrompt, history: history, maxTokens: maxTokens,
                                 onProgress: { p in
                                     sink.yield(.activity(.researching(p.stage, index: p.subQuestionIndex.map { $0 + 1 }, count: p.subQuestionCount)))
                                 },
                                 onToken: { sink.yield(.piece($0)) }, shouldStop: { stop.value })
                        return (r.citations, r.timedOut)
                    }
                    return try await Self.adaptive(q, systemPrompt: systemPrompt, styleReminder: styleReminder, history: history, maxTokens: maxTokens,
                                                    services: services, stop: stop, sink: sink)
                }
                for await e in events {
                    switch e {
                    case .piece(let p): onPiece(p)
                    case .activity(let a): if firstAt == nil { activity = a }
                    }
                }
                (sources, timedOut) = try await work.value
            } else {
                let pipeline = AnswerPipeline(session: session, retriever: services.retriever)
                let request = AnswerRequest(query: q, systemPrompt: systemPrompt, styleReminder: styleReminder, maxTokens: maxTokens,
                                            history: history, enableThinking: tweaks.thinkingEnabled)
                for try await e in pipeline.answer(request) {
                    switch e {
                    case .stage(let s):
                        if !stopping { activity = s == .retrieving ? .retrieving : s == .thinking ? .thinking : .generating }
                    case .sources(let chunks, _, _, _): sources = chunks
                    case .piece(let p): onPiece(p)
                    case .done(let r):
                        metrics = r.metrics
                        retrievalMs = r.retrievalMs
                    }
                }
            }
        } catch is CancellationError {
        } catch {
            if case ChatError.noModel = error {
                self.error = String(localized: "No answer model is installed. Download one in Models.")
            } else {
                self.error = error.localizedDescription
            }
        }

        let shown = sources.enumerated().map { ChatSource(number: $0.offset + 1, chunk: $0.element) }
        let stopped = stopFlag.value
        var receipt: Receipt?
        if let firstAt, tokens > 0 {
            let end = clock.now
            let wallRate = Double(tokens) / max(Self.seconds(firstAt.duration(to: end)), 1e-3)
            let decodeRate = metrics?.decodeTokPerSec ?? 0
            receipt = Receipt(
                totalMs: Self.seconds(startAt.duration(to: end)) * 1000, ttftMs: Self.seconds(startAt.duration(to: firstAt)) * 1000,
                tokPerSec: decodeRate > 0 ? decodeRate : wallRate, tokens: (metrics?.generatedTokens ?? 0) > 0 ? metrics!.generatedTokens : tokens,
                model: modelLabel, retrievalMs: retrievalMs, prefillMs: metrics?.prefillMs, contextTokens: metrics?.promptTokens, loadMs: loadMs)
        }
        let finalText = text
        let meta = (!shown.isEmpty || receipt != nil) ? MessageMeta.encode(shown, receipt) : nil
        let maxSessions = settings.maxSavedSessions
        _ = try? await services.background { s in
            try s.chats.upsertMessage(sessionId: sid, role: "assistant", text: finalText, id: answerId)
            if let meta { try s.chats.setMessageMeta(messageId: answerId, meta: meta) }
            try s.chats.prune(maxSessions: maxSessions)
        }
        if let i = messages.lastIndex(where: { $0.id == answerId }) {
            messages[i].text = finalText
            messages[i].sources = shown
            messages[i].stopped = stopped
            messages[i].timedOut = timedOut
            messages[i].receipt = receipt
        }
        if let receipt { lastTokPerSec = receipt.tokPerSec }
        answeringId = nil
        activity = nil
        stopping = false
        let all = prior + [ChatItem(id: userId, role: "user", text: q), ChatItem(id: answerId, role: "assistant", text: finalText)]
        afterAnswer(sessionId: sid, isNewSession: isNewSession, stopped: stopped, all: all, systemPrompt: systemPrompt, hadSources: !sources.isEmpty)
        onSessionsChanged?()
    }

    /// runAdaptiveChat: plan with the installed models and the user's routing settings, then execute.
    nonisolated private static func adaptive(
        _ q: String, systemPrompt: String, styleReminder: String?, history: ConversationHistory, maxTokens: Int,
        services: BoarServices, stop: StopFlag, sink: AsyncStream<Event>.Continuation
    ) async throws -> ([Chunk], Bool) {
        let s = services.settings
        let statuses = services.catalog.models.filter { $0.kind == .llm }.map { m in
            Profiles.AvailableModel(RoutableModel(id: m.id, isLanguageModel: true, sizeBytes: m.sizeBytes, roles: m.capabilities?.roles,
                                                  estimatedMemoryMb: m.capabilities?.estimatedMemoryMb,
                                                  estimatedTokensPerSecond: m.capabilities?.estimatedTokensPerSecond),
                                    present: services.isPresent(m))
        }
        let preset = s.routingPreset.flatMap(RoutingPreset.init(rawValue:)) ?? .default
        var overrides: [ModelRole: String] = [:]
        for (k, v) in s.modelRoleAssignments() { if let role = ModelRole.of(k) { overrides[role] = v } }
        let plan = AdaptivePlan.plan(query: q, statuses: statuses, preset: preset, overrides: overrides, activeModelId: s.activeModelId("llm"),
                                     deviceRamBytes: services.totalRamBytes, maxTokens: maxTokens)
        let tweaks = s.engineTweaks
        let r = try await PlanExecutor(host: services.host, retriever: services.retriever, timeoutFor: { tweaks.stageTimeoutMs(nPredict: $0) })
            .execute(plan: plan.plan, input: PipelineInput(query: q, systemPrompt: systemPrompt, styleReminder: styleReminder, history: history),
                     onToken: { sink.yield(.piece($0)) },
                     onStepStart: { step in sink.yield(.activity(step.type == .retrieve ? .retrieving : .thinking)) },
                     shouldStop: { stop.value })
        if r.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !stop.value {
            throw ChatError.adaptive(r.warnings.joined(separator: ", "))
        }
        return (r.citations, r.timedOut)
    }

    /// Stops a title or summary still being written instead of making the question wait for it.
    private func stopBackground() async {
        guard let running = background else { return }
        running.cancel()
        services.host.cancel()
        await running.value
        background = nil
    }

    /// After an answer: a new chat gets a model-written title (autoGenerateTitles); a long one gets its older turns
    /// summarized (autoSummarize, past historyTurnThreshold), in the background.
    private func afterAnswer(sessionId: String, isNewSession: Bool, stopped: Bool, all: [ChatItem], systemPrompt: String?, hadSources: Bool) {
        if stopped { return }
        let s = services.settings
        guard let session = services.host.current else { return }
        let services = services
        let gen = SessionEngine(session)
        let thinking = s.engineTweaks.thinkingEnabled
        if isNewSession && s.autoGenerateTitles {
            guard let first = all.first(where: { $0.isUser })?.text else { return }
            background = Task {
                if let title = try? await Summarize.title(gen, firstUserMessage: first), !Task.isCancelled {
                    _ = try? await services.background { try $0.chats.setTitle(sessionId: sessionId, title: title) }
                    self.onSessionsChanged?()
                }
                if !Task.isCancelled { await Self.warmPrefix(session, systemPrompt: systemPrompt, withSources: hadSources, thinking: thinking) }
            }
        } else if s.autoSummarize && all.count / 2 > s.historyTurnThreshold {
            let older = Array(all.dropLast(Self.verbatimMessageCount))
            if older.isEmpty { return }
            background = Task {
                let previous = try? await services.background { try $0.chats.listSessions().first { $0.id == sessionId }?.summary }
                // Bounded like the answer's history: a whole detailed chat took tens of seconds to read.
                let turns = HistoryBudget.budget(older.map { ConversationTurn(role: $0.role, text: $0.isUser ? $0.text : AnswerText.stripThinking($0.text)) })
                if let summary = try? await Summarize.summary(gen, turns: turns, previousSummary: previous ?? nil), !Task.isCancelled {
                    _ = try? await services.background { try $0.chats.setSummary(sessionId: sessionId, summary: summary) }
                }
                if !Task.isCancelled { await Self.warmPrefix(session, systemPrompt: systemPrompt, withSources: hadSources, thinking: thinking) }
            }
        }
    }

    /// A title or summary left its own prompt in the KV cache: prefill the answer's system head back so the next
    /// question reuses it (#72's warm-up).
    nonisolated private static func warmPrefix(_ session: any TextModelSession, systemPrompt: String?, withSources: Bool, thinking: Bool) async {
        let (head, plain) = RagPure.answerPromptPrefix(systemPrompt: systemPrompt, withContext: withSources)
        let input: GenerationRequest.Input = session.capabilities.hasChatTemplate ? .messages([ChatMessage(role: .system, content: head)]) : .prompt(plain)
        await session.prewarm(input, enableThinking: thinking)
    }

    private static func seconds(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }
}

enum ChatError: LocalizedError {
    case noModel
    case adaptive(String)

    var errorDescription: String? {
        switch self {
        case .noModel: String(localized: "No answer model is installed.")
        case .adaptive(let w): String(localized: "Adaptive routing produced no answer: \(w)")
        }
    }
}

/// The Stop button's flag, read by the engine's `shouldStop` closures on their own tasks.
final class StopFlag: Sendable {
    private let flag = Atomic<Bool>(false)
    var value: Bool { flag.load(ordering: .relaxed) }
    func set(_ v: Bool) { flag.store(v, ordering: .relaxed) }
}
