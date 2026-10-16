import BoarCore
import BoarModels
import BoarRAG
import Metal
import SwiftUI
import UIKit

/// Hardware telemetry (android TelemetrySection / UsageStatsContent): this iPhone, what BOAR uses now, and the
/// evaluations it ran. Read only; nothing here leaves the phone.
struct TelemetrySection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    @State private var storage: Int64?
    @State private var footprint: Int64 = 0
    @State private var evals: (count: Int, last: String?) = (0, nil)

    var body: some View {
        let topology = services.topology
        let performance = topology.cores.filter { $0.maxKhz == topology.cores.map(\.maxKhz).max() }.count
        Section {
            ValueRow(label: "Device", value: "\(Self.machine) · iOS \(UIDevice.current.systemVersion)")
            ValueRow(label: "Cores", value: String(localized: "\(topology.cores.count) (\(performance) performance)"))
            ValueRow(label: "GPU", value: MTLCreateSystemDefaultDevice()?.name ?? "—")
            ValueRow(label: "RAM", value: FeatureFormat.gigabytes(services.totalRamBytes))
            ValueRow(label: "Memory Available to BOAR", value: DeviceMemory.availableBytes.map(FeatureFormat.gigabytes) ?? "—")
            ValueRow(label: "App Memory Now", value: FeatureFormat.gigabytes(footprint))
            ValueRow(label: "BOAR's Storage", value: storage.map(FeatureFormat.gigabytes) ?? "…")
            ValueRow(label: "Chats Saved", value: "\(model.sessions.count)")
            ValueRow(label: "Evaluation Runs", value: "\(evals.count)")
            ValueRow(label: "Last Evaluation", value: evals.last ?? String(localized: "None yet"))
        } header: {
            Text("Hardware Telemetry")
        } footer: {
            Text("Nothing here leaves the iPhone. Evaluation results are shared only from the Evaluation screen, after you see what's sent.")
        }
        .task {
            footprint = AppMemory.footprintBytes()
            storage = try? await services.background { $0.storageUsedBytes() }
            if let runner = model.evaluation?.runner {
                evals = await Task.detached { Self.lastEval(runner) }.value
            }
        }
    }

    /// "iPhone14,5" (the model identifier).
    static var machine: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// "9/10 answered · median 11.2 tok/s · Oct 15, 2026".
    nonisolated private static func lastEval(_ runner: EvalRunner) -> (Int, String?) {
        let runs = runner.savedRuns()
        guard let file = runs.last, let text = try? String(contentsOf: file, encoding: .utf8) else { return (runs.count, nil) }
        let rows = text.split(separator: "\n").compactMap { JSONValue(jsonString: String($0)) }
        let tps = rows.compactMap { $0["tokPerSec"]?.doubleValue }.sorted()
        let ok = rows.filter { $0["outcome"]?.stringValue == "success" }.count
        let median = tps.isEmpty ? "—" : String(format: "%.1f", tps[tps.count / 2])
        let date = EvalRunner.modified(file).formatted(date: .abbreviated, time: .omitted)
        return (runs.count, String(localized: "\(ok)/\(rows.count) answered · median \(median) tok/s · \(date)"))
    }
}

/// Settings → Recovery → Erase All Data (Android's "clear app data", which iOS has no API for): every downloaded file,
/// document, chat and BOAR setting. The knowledge base file stays open and is emptied instead of deleted.
enum DataPurge {
    @MainActor
    static func eraseAll(services: BoarServices, lock: AppLock?) async {
        await services.host.unload()
        await services.embedder.unload()
        services.packs.reload()
        _ = try? await services.background { s in
            try s.chats.clearAll()
            for c in try s.knowledgeBase.collections() { try s.knowledgeBase.deleteCollection(c.id) }
            _ = try s.knowledgeBase.deleteSeedChunksWithPrefix("wiki-")
            let fm = FileManager.default
            for name in ["models", "corpus", ".resume", "integrity.json", "setup_progress.json", "discovered_models.json", "model-load.marker.json"] {
                try? fm.removeItem(at: s.filesDir.appending(path: name))
            }
            return ()
        }
        if let lock, lock.enabled { await lock.eraseChatsAndReset() }
        services.settings.resetPreferences()
        for key in ["activeModelId", "modelRoleAssignments", "lastLoadedModelId", ModelBackend.settingsKey] {
            services.settings.setJSONValue(nil, forKey: key)
        }
        await SpotlightDonor().sync([], locked: true)
    }
}
