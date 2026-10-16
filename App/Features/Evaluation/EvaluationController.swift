import BoarAnswer
import BoarCore
import Foundation
import Observation
import UIKit

/// The Evaluation screen's state (port of android `EvaluationViewModel`): the fixed set against the chosen models,
/// saved as it runs and shared as JSONL or CSV. Also answers device requests a connected computer leaves in
/// `Documents/eval/requests/pending.json` (DeviceEvalRunner's polling), and shows their progress here.
@MainActor
@Observable
final class EvaluationController {
    private(set) var configs: [EvalConfig]?
    var selected: Set<String> = []
    private(set) var queries: [EvalQuery] = []
    private(set) var setVersion = ""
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

    @ObservationIgnored let runner: EvalRunner
    @ObservationIgnored private let services: BoarServices
    /// The chat is answering: an evaluation would fight it for the model and memory.
    @ObservationIgnored var chatBusy: @MainActor () -> Bool = { false }
    @ObservationIgnored private var polling: Task<Void, Never>?

    init(services: BoarServices) {
        self.services = services
        runner = EvalRunner(services: services)
    }

    var appVersion: String { runner.appVersion }

    func load() {
        guard configs == nil else { return }
        let models = runner.installedModels()
        configs = models.map { EvalConfig.model(modelId: $0.id, label: $0.label) }
        selected = Set(configs?.map(\.id) ?? [])
        let set = (try? runner.evalSets())?.evalSet ?? []
        queries = set
        setVersion = set.first?.setVersion ?? ""
    }

    /// The installed models changed (a download or a removal).
    func reloadConfigs() {
        configs = nil
        load()
    }

    func toggle(_ id: String) {
        guard !running else { return }
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    var chosen: [EvalConfig] { (configs ?? []).filter { selected.contains($0.id) } }

    func run() {
        let chosen = chosen
        guard !running, !chosen.isEmpty, !chatBusy() else { return }
        start(chosen, queries, requestId: nil)
    }

    func stop() {
        stopping = true
        runner.stop()
    }

    private func start(_ configs: [EvalConfig], _ queries: [EvalQuery], requestId: String?, onDone: (@MainActor (EvalRunner.RunResult?, Error?) -> Void)? = nil) {
        running = true
        stopping = false
        rows = []
        runId = nil
        savedPath = nil
        stopped = false
        error = nil
        self.requestId = requestId
        // A long run with the phone on the desk: the screen stays on (keepScreenOn).
        UIApplication.shared.isIdleTimerDisabled = true
        let runner = runner
        let services = services
        Task {
            // One model in memory at a time: the chat's is reloaded on its next message.
            await services.host.unload()
            var result: EvalRunner.RunResult?
            var failure: Error?
            do {
                result = try await Task.detached(priority: .userInitiated) {
                    try await runner.runConfigs(configs, queries,
                                                onProgress: { p in Task { @MainActor in self.progress = p } },
                                                onRow: { row in Task { @MainActor in self.rows.append(row) } })
                }.value
                if let result {
                    runId = result.runId
                    savedPath = "Documents/eval/\(result.file.lastPathComponent)"
                    stopped = result.stopped
                    rows = result.rows
                }
            } catch {
                failure = error
                self.error = error.localizedDescription
            }
            onDone?(result, failure)
            running = false
            stopping = false
            progress = nil
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    // MARK: export

    func exportFile(jsonl: Bool) -> ExportedFile? {
        guard let runId else { return nil }
        let rows = rows
        return ExportedFile(filename: "\(runId).\(jsonl ? "jsonl" : "csv")") {
            Data((jsonl ? rows.map(\.jsonString).joined(separator: "\n") : EvalRunner.toCsv(rows)).utf8)
        }
    }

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
        switch DeviceEval.resolve(request, installed: installed, evalSet: sets.evalSet, adaptiveLabel: EvalRunner.adaptiveLabel, extraSets: sets.extraSets) {
        case .err(let message):
            runner.writeStatus(request.requestId, [("state", "failed"), ("error", .string(message)), ("installedModels", installedIds)])
        case .ok(let configs, let queries):
            let ids = JSONValue(strings: configs.map(\.id))
            let total = JSONValue(configs.count * queries.count)
            runner.writeStatus(request.requestId, [("state", "accepted"), ("configs", ids), ("total", total), ("completed", 0), ("installedModels", installedIds)])
            let rid = request.requestId
            start(configs, queries, requestId: rid) { result, error in
                if let result {
                    runner.writeStatus(rid, [("state", "done"), ("configs", ids), ("total", total), ("completed", JSONValue(result.rows.count)),
                                             ("runId", .string(result.runId)), ("resultPath", .string("Documents/eval/\(result.runId).jsonl")),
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
                                                 ("current", .string("\(p.config.id) / \(p.query.id)")), ("installedModels", installedIds)])
                    }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }
    }
}
