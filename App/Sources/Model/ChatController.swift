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
    /// The answering model's catalog label (the receipt keeps it).
    private(set) var modelLabel: String?
    /// The answering model's plain name ("Fast", "Accurate"), for the chat's subtitle.
    private(set) var modelName: String?
    /// Where it runs: "on this \(Platform.deviceNoun)", "on this Mac", "on mac-mini.local:8080".
    private(set) var modelPlace = String(localized: "on this \(Platform.deviceNoun)")
    private(set) var noModel = false
    private(set) var technicalDetails = false
    private(set) var loadingModel = false
    private(set) var personalityId: String
    private(set) var stopping = false
    private(set) var suggestions: [String] = []
    private(set) var deepResearch = false
    /// A failure before the answer row exists (the chat couldn't be created).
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
    /// The chat being answered, while another chat (or a new one) is on screen: its messages keep receiving the
    /// answer here and come back on screen when it is opened again. One model, so the other chat waits to ask.
    @ObservationIgnored private var parked: [ChatItem]?
    /// The chat the running answer belongs to.
    private(set) var answeringSessionId: String?

    init(services: BoarServices) {
        self.services = services
        personalityId = services.settings.personalityId ?? services.personalities.defaultId
        deepResearch = services.settings.deepResearchMode
        technicalDetails = services.settings.showLiveStats
        refreshModel()
    }

    /// The model is writing an answer, in any chat.
    var isAnswering: Bool { answeringId != nil }
    /// The open chat is the one being answered (its composer shows Stop).
    var answersHere: Bool { isAnswering && parked == nil }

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

    /// Back from settings: the tone, Deep Research and model may have changed.
    func refreshSettings() async {
        personalityId = services.settings.personalityId ?? services.personalities.defaultId
        deepResearch = services.settings.deepResearchMode
        technicalDetails = services.settings.showLiveStats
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
            modelName = modelLabel
            modelPlace = String(localized: "on this \(Platform.deviceNoun)")
            noModel = false
        } else if services.backend == .remote, let server = RemoteConfig.server(services.settings) {
            modelLabel = services.host.current.map { $0.info.name } ?? server.displayName
            // "Qwen2.5-1.5B-Instruct-Q4_K_M" → "Qwen2.5-1.5B-Instruct": the quantization says nothing to a reader.
            modelName = services.host.current.map { shortModelLabel($0.info.name).replacing(/[-_.](I?Q\d\w*|BF16|F16|F32)$/, with: "") }
                ?? String(localized: "Network model")
            modelPlace = String(localized: "on \(server.displayName)")
            noModel = false
        } else {
            modelPlace = String(localized: "on this \(Platform.deviceNoun)")
            modelLabel = m.map { shortModelLabel($0.label) }
            modelName = m?.friendlyName
            noModel = m == nil
        }
        let installed = services.catalog.corpusCatalog.filter(services.isPresent).map(\.id)
        suggestions = services.suggestions.forModel(m?.id, language: "en", installed: installed)
    }

    /// Loads the model when the chat opens, so the first answer doesn't wait for it.
    func preload() {
        guard services.activeModel() != nil || services.backend != .llama, !loadingModel else { return }
        loadingModel = true
        let services = services
        Task {
            _ = await services.activeSession()
            let crash = services.loadGuard.consume()
            self.loadingModel = false
            self.loadCrash = crash
            if crash != nil || services.backend == .remote { self.refreshModel() }
        }
    }

    // MARK: sessions

    func newChat() {
        parkAnsweringChat()
        sessionId = nil
        messages = []
        error = nil
    }

    func openSession(_ id: String) {
        guard id != sessionId else { return }
        // Back to the chat being answered: its live messages, not the database (the answer is saved when it ends).
        if id == answeringSessionId, let live = parked {
            parked = nil
            messages = live
            sessionId = id
            error = nil
            return
        }
        parkAnsweringChat()
        Task {
            let records = (try? await services.background { try $0.chats.messages(sessionId: id) }) ?? []
            // The answering chat was opened again meanwhile.
            guard self.parked == nil || self.answeringSessionId != id else { return }
            self.messages = records.map { r in
                ChatItem(id: r.id, role: r.role, text: r.text, sources: MessageMeta.sources(r.meta), feedback: r.feedback, receipt: MessageMeta.receipt(r.meta))
            }
            self.sessionId = id
            self.error = nil
        }
    }

    /// Leaving the chat being answered: its messages move aside and the answer keeps writing into them.
    private func parkAnsweringChat() {
        if isAnswering, parked == nil, sessionId == answeringSessionId { parked = messages }
    }

    /// The answer being written, wherever its chat is: on screen, or parked while another chat is open.
    private func updateAnswer(_ id: String, _ change: (inout ChatItem) -> Void) {
        if parked == nil, let i = messages.lastIndex(where: { $0.id == id }) {
            change(&messages[i])
        } else if parked != nil, let i = parked!.lastIndex(where: { $0.id == id }) {
            change(&parked![i])
        }
    }

    /// The chat and its messages; the open one becomes a new chat. Not the chat still being answered.
    func deleteSession(_ id: String) async {
        if isAnswering && answeringSessionId == id { return }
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
        // A title or summary cut by this cancel would be saved as "New chat" or empty.
        background?.cancel()
        services.host.cancel()
    }

    /// false when nothing was sent: empty, or another chat is still being answered (one model at a time).
    @discardableResult
    func send(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return false }
        guard job == nil else {
            toast = String(localized: "BOAR is still answering in another chat")
            return false
        }
        stopFlag.set(false)
        job = Task {
            await self.answer(q)
            self.answerEnded()
        }
        return true
    }

    /// The question an answer replied to (the user message just before it).
    func question(for answerId: String) -> String? {
        guard let i = messages.firstIndex(where: { $0.id == answerId }), i > 0, messages[i - 1].isUser else { return nil }
        return messages[i - 1].text
    }

    /// Try Again on a failed answer: the failed row goes away and the same question is answered again, under the same
    /// saved question (a failed answer with no text was never saved).
    func retry(_ answerId: String) {
        guard job == nil, canRetry(answerId), let i = messages.firstIndex(where: { $0.id == answerId }), i > 0, messages[i - 1].isUser else { return }
        let question = messages[i - 1]
        messages.remove(at: i)
        stopFlag.set(false)
        job = Task {
            // A failure that had written some text was saved: the new answer replaces it.
            _ = try? await services.background { try $0.chats.deleteMessage(id: answerId) }
            await self.answer(question.text, savedQuestionId: question.id)
            self.answerEnded()
        }
    }

    /// Try Again answers the chat's last question only: the new answer goes at the end, with every turn as history.
    func canRetry(_ answerId: String) -> Bool { messages.last?.id == answerId }

    private func answerEnded() {
        job = nil
        // The answer is saved: a parked chat reopens from the database like any other.
        parked = nil
        answeringSessionId = nil
    }

    /// Records what the answer is doing now, as the status line and as a step of the answer (a new step only when the
    /// kind changes; a new sub-question updates the current one).
    private func enter(_ a: ChatActivity, answerId: String) {
        activity = a
        var step = AnswerStep(kind: a.stepKind, startedAt: .now)
        if case .researching(_, let index, let count) = a { step.index = index; step.count = count }
        updateAnswer(answerId) { m in
            if let last = m.steps.last, last.kind == step.kind {
                if last.index != step.index { m.steps[m.steps.count - 1].index = step.index }
                if last.count != step.count { m.steps[m.steps.count - 1].count = step.count }
            } else {
                m.steps.append(step)
            }
        }
    }

    private enum Event: Sendable {
        case piece(String)
        case activity(ChatActivity)
    }

    private func answer(_ q: String, savedQuestionId: String? = nil) async {
        await stopBackground()
        let services = services
        let settings = services.settings
        let isNewSession = sessionId == nil
        let prior = messages.filter { !$0.text.isEmpty && $0.id != savedQuestionId }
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
        let userId = savedQuestionId ?? services.chats.newId()
        let answerId = services.chats.newId()
        if savedQuestionId == nil {
            _ = try? await services.background { try $0.chats.addMessage(sessionId: sid, role: "user", text: q, id: userId) }
        }
        sessionId = sid
        error = nil
        answeringId = answerId
        answeringSessionId = sid
        activity = nil
        liveTokPerSec = nil
        if savedQuestionId == nil { messages.append(ChatItem(id: userId, role: "user", text: q)) }
        messages.append(ChatItem(id: answerId, role: "assistant", text: ""))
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
        var failure: Error?
        /// Reasoning models: when the reasoning started, and whether it is still to be checked for.
        var thinkingAt: ContinuousClock.Instant?
        var thinkingOpen = true

        let mark = BoarPerf.begin("answer", deepResearch ? "deep" : settings.adaptiveRoutingEnabled ? "adaptive" : "default")
        // The screen shows the text at a steady pace that follows the model's rate, not in token bursts.
        let pacer = RevealPacer { [weak self] shownText in
            self?.updateAnswer(answerId) { $0.text = shownText }
        }

        func onPiece(_ piece: String) {
            // A Stop that came before this generation started was cleared by it (seam contract): cancel it now.
            if stopFlag.value { services.host.cancel() }
            tokens += 1
            let now = clock.now
            if firstAt == nil {
                firstAt = now
                BoarPerf.event("answer.firstToken")
            }
            text += piece
            let elapsed = Self.seconds(firstAt!.duration(to: now))
            if elapsed > 0.5 { liveTokPerSec = Double(tokens) / elapsed }
            pacer.receive(text)
            // The reasoning of a thinking model is a thinking step; the answer after it is writing.
            if thinkingOpen {
                let split = AnswerText.splitThinking(text)
                if split.thinkingInProgress {
                    if thinkingAt == nil { thinkingAt = now }
                    if activity?.stepKind != .thinking { enter(.thinking, answerId: answerId) }
                    return
                }
                thinkingOpen = false
                if split.thinking != nil {
                    let seconds = Self.seconds((thinkingAt ?? firstAt!).duration(to: now))
                    updateAnswer(answerId) { $0.thinkingSeconds = seconds }
                }
            }
            if activity?.stepKind != .writing { enter(.generating, answerId: answerId) }
        }

        do {
            if services.host.current == nil { enter(.loadingModel, answerId: answerId) }
            guard let session = await services.activeSession() else {
                if services.backend == .remote {
                    throw ChatError.remoteUnreachable(services.host.lastRemoteError ?? String(localized: "Add the Mac's address in Settings → Advanced → Engine."))
                }
                noModel = true
                throw ChatError.noModel
            }
            loadMs = services.host.lastLoadMs
            // Stop during "Loading the model…": nothing was generating for the cancel to reach.
            if stopFlag.value { throw CancellationError() }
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
                    case .activity(let a): if firstAt == nil { enter(a, answerId: answerId) }
                    }
                }
                (sources, timedOut) = try await work.value
            } else {
                let pipeline = AnswerPipeline(session: session, retriever: services.retriever)
                let stop = stopFlag
                let request = AnswerRequest(query: q, systemPrompt: systemPrompt, styleReminder: styleReminder, maxTokens: maxTokens,
                                            history: history, enableThinking: tweaks.thinkingEnabled, shouldStop: { stop.value })
                for try await e in pipeline.answer(request) {
                    switch e {
                    case .stage(let s):
                        // The writing step starts with the first word (onPiece), after any reasoning.
                        if !stopping && s != .generating { enter(s == .retrieving ? .retrieving : .thinking, answerId: answerId) }
                    case .sources(let chunks, _, _, _):
                        sources = chunks
                        // Numbered now, so the citations are tappable while the answer streams.
                        updateAnswer(answerId) { m in
                            m.sources = chunks.enumerated().map { ChatSource(number: $0.offset + 1, chunk: $0.element) }
                            m.sourceCount = chunks.count
                        }
                    case .piece(let p): onPiece(p)
                    case .done(let r):
                        metrics = r.metrics
                        retrievalMs = r.retrievalMs
                    }
                }
            }
        } catch is CancellationError {
        } catch {
            failure = error
        }

        // Cancelled without Stop: the model was unloaded under it (a settings or model change).
        let stopped = stopFlag.value || metrics?.stopReason == "cancelled"
        // The context filled up (llama_decode failed): the answer ends mid-sentence.
        let cutShort = metrics?.stopReason == "decode failed"
        if failure == nil, !stopped, AnswerText.stripThinking(text).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            failure = ChatError.emptyAnswer
        }
        mark.end("\(tokens) tokens\(failure == nil ? "" : ", failed")")
        let shown = sources.enumerated().map { ChatSource(number: $0.offset + 1, chunk: $0.element) }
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
        await pacer.finish()
        let finalText = text
        let meta = (!shown.isEmpty || receipt != nil) ? MessageMeta.encode(shown, receipt) : nil
        let maxSessions = settings.maxSavedSessions
        // An answer with no text (failed, or stopped before its first word) stays on screen but is not saved.
        let keep = !finalText.isEmpty
        _ = try? await services.background { s in
            if keep {
                try s.chats.upsertMessage(sessionId: sid, role: "assistant", text: finalText, id: answerId)
                if let meta { try s.chats.setMessageMeta(messageId: answerId, meta: meta) }
            }
            try s.chats.prune(maxSessions: maxSessions)
        }
        let answerSeconds = Self.seconds(startAt.duration(to: clock.now))
        updateAnswer(answerId) { m in
            m.text = finalText
            m.sources = shown
            if m.steps.contains(where: { $0.kind == .searching }) { m.sourceCount = shown.count }
            m.stopped = stopped
            m.cutShort = cutShort
            m.timedOut = timedOut
            m.receipt = receipt
            m.answerSeconds = answerSeconds
            if let failure {
                m.failureNoModel = { if case ChatError.noModel = failure { true } else { false } }()
                m.failure = m.failureNoModel
                    ? String(localized: "No answer model is installed. Download one in Models.")
                    : failure.localizedDescription
            }
        }
        answeringId = nil
        activity = nil
        stopping = false
        let all = prior + [ChatItem(id: userId, role: "user", text: q), ChatItem(id: answerId, role: "assistant", text: finalText)]
        if keep {
            afterAnswer(sessionId: sid, isNewSession: isNewSession, stopped: stopped, all: all, systemPrompt: systemPrompt, hadSources: !sources.isEmpty)
        }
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
    case remoteUnreachable(String)
    case emptyAnswer

    var errorDescription: String? {
        switch self {
        case .noModel: String(localized: "No answer model is installed.")
        case .adaptive(let w): String(localized: "Adaptive routing produced no answer: \(w)")
        case .remoteUnreachable(let why): why
        case .emptyAnswer: String(localized: "The model ended without writing an answer.")
        }
    }
}

/// The Stop button's flag, read by the engine's `shouldStop` closures on their own tasks.
final class StopFlag: Sendable {
    private let flag = Atomic<Bool>(false)
    var value: Bool { flag.load(ordering: .relaxed) }
    func set(_ v: Bool) { flag.store(v, ordering: .relaxed) }
}

#if DEBUG
extension ChatController {
    /// UI audit (`-uiScreen chat-streaming`): an answer in progress under the open chat, without a model.
    func debugShowAnswering(question: String, partial: String, activity: ChatActivity, deepResearch: Bool) {
        let answerId = "debug-answer"
        let start = Date.now.addingTimeInterval(-6)
        var item = ChatItem(id: answerId, role: "assistant", text: partial)
        switch activity {
        case .researching:
            item.steps = [AnswerStep(kind: .splitting, startedAt: start),
                          AnswerStep(kind: .subQuestion, startedAt: start.addingTimeInterval(2.1), index: 2, count: 4)]
        case .retrieving:
            item.steps = [AnswerStep(kind: .searching, startedAt: start)]
        default:
            item.steps = [AnswerStep(kind: .searching, startedAt: start), AnswerStep(kind: .thinking, startedAt: start.addingTimeInterval(0.4)),
                          AnswerStep(kind: .writing, startedAt: start.addingTimeInterval(3.6))]
            item.sourceCount = 3
        }
        messages += [ChatItem(id: "debug-question", role: "user", text: question), item]
        answeringId = answerId
        self.activity = activity
        self.deepResearch = deepResearch
        liveTokPerSec = partial.isEmpty ? nil : 9.4
    }

    /// UI audit (`-uiScreen chat-error / chat-no-model`): a question whose answer failed.
    func debugShowFailure(question: String, noModel: Bool) {
        var item = ChatItem(id: "debug-failed", role: "assistant", text: "")
        item.failureNoModel = noModel
        item.failure = noModel
            ? String(localized: "No answer model is installed. Download one in Models.")
            : "The model stopped unexpectedly while writing the answer."
        messages += [ChatItem(id: "debug-failed-question", role: "user", text: question), item]
    }

    /// UI audit (`-uiScreen chat-load-crash`): the notice after a model closed the app while loading.
    func debugShowLoadCrash() {
        loadCrash = LoadGuard.Crash(crashedModelId: "qwen3-4b-instruct-2507-q4km", crashedLabel: "Qwen3-4B-Instruct-2507",
                                    fallbackModelId: "qwen2.5-1.5b-instruct-q4km", fallbackLabel: "Qwen2.5-1.5B-Instruct", at: 0)
    }
}
#endif
