import BoarCore
import Foundation

/// What an evaluation run ran on, written next to its rows as `<runId>.manifest.json` (android engine/eval
/// `RunManifest.kt`, 2.2.0; adam, Dec 8: "maybe we need to upgrade how we measure"). A run says where it ran (`kind`),
/// the build, the device, the models and packs with their sizes and hashes, the styles, the creativity and the question
/// sets; `scripts/eval-index.mjs` compares only runs with the same `comparisonKey`.
public struct RunManifest: Codable, Sendable, Equatable {
    public static let phone = "phone"
    public static let desktop = "desktop"
    public static let schemaVersion = 1

    /// A file the run read: its id, path (relative to the app's files), size and SHA-256 when known.
    public struct Item: Codable, Sendable, Equatable {
        public var id: String
        public var file: String?
        public var sizeBytes: Int64?
        public var sha256: String?

        public init(id: String, file: String? = nil, sizeBytes: Int64? = nil, sha256: String? = nil) {
            self.id = id
            self.file = file
            self.sizeBytes = sizeBytes
            self.sha256 = sha256
        }
    }

    public var runId: String
    /// `phone` (the app's runner) or `desktop`.
    public var kind: String
    public var createdAt: Int64
    public var appVersion: String?
    /// The git commit the app was built from; nil when the build doesn't say.
    public var buildCommit: String?
    public var device: String?
    public var totalRamBytes: Int64?
    /// The answer models the run's configs use.
    public var models: [Item]
    /// The knowledge packs searched, by the id the rows' sources carry.
    public var packs: [Item]
    public var searchModel: Item?
    /// Whether the knowledge base (the built-in articles, the user's files) was searched with the packs; nil: unknown.
    public var knowledgeBase: Bool?
    public var styles: [String]
    /// `AnswerTemperature`'s level id and its temperature.
    public var creativity: String?
    public var temperature: Float?
    /// The rows' evalSetVersion values (topics, sets).
    public var questionSets: [String]
    public var schema: Int

    public init(runId: String, kind: String, createdAt: Int64, appVersion: String? = nil, buildCommit: String? = nil, device: String? = nil,
                totalRamBytes: Int64? = nil, models: [Item] = [], packs: [Item] = [], searchModel: Item? = nil, knowledgeBase: Bool? = nil,
                styles: [String] = [], creativity: String? = nil, temperature: Float? = nil, questionSets: [String] = [],
                schema: Int = RunManifest.schemaVersion) {
        self.runId = runId
        self.kind = kind
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.buildCommit = buildCommit
        self.device = device
        self.totalRamBytes = totalRamBytes
        self.models = models
        self.packs = packs
        self.searchModel = searchModel
        self.knowledgeBase = knowledgeBase
        self.styles = styles
        self.creativity = creativity
        self.temperature = temperature
        self.questionSets = questionSets
        self.schema = schema
    }

    public static func fileName(_ runId: String) -> String { "\(runId).manifest.json" }

    /// What two runs must share to be compared: where they ran, the packs, the search model, the knowledge base, the styles,
    /// the creativity and the question sets. The models and the build may differ: those are what a comparison is about.
    public func comparisonKey() -> String {
        [kind, packs.map(\.id).sorted().joined(separator: ","), searchModel?.sha256 ?? searchModel?.id ?? "", knowledgeBase.map { String($0) } ?? "",
         styles.sorted().joined(separator: ","), creativity ?? "", questionSets.sorted().joined(separator: ",")].joined(separator: "|")
    }

    @discardableResult
    public func write(to dir: URL) -> URL {
        let url = dir.appending(path: Self.fileName(runId))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self) { try? data.write(to: url, options: .atomic) }
        return url
    }

    public static func read(_ url: URL) -> RunManifest? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(RunManifest.self, from: $0) }
    }
}

/// Whether a phone row's times count (android `RowValidity`): the Nov 29 X6 run timed two answers behind the lock screen
/// and published their medians as speed. A row now says it. Unknown (an older run) counts.
public enum RowValidity {
    /// The Android thermal status SEVERE; on iOS `ProcessInfo.ThermalState.serious` (2) is the first level that slows the phone,
    /// so the app maps iOS states onto this scale before asking (see `EvalRunner.thermalStatus`).
    public static let thermalSevere = 3

    public static func timingValid(screenOn: Bool?, thermalStatus: Int?) -> Bool { reason(screenOn: screenOn, thermalStatus: thermalStatus) == nil }

    /// Two readings of one row (when it started and when it ended) as one: the screen off at either is off, the hotter counts.
    public static func worst(_ a: (screenOn: Bool?, thermal: Int?), _ b: (screenOn: Bool?, thermal: Int?)) -> (screenOn: Bool?, thermal: Int?) {
        let screen: Bool? = (a.screenOn == false || b.screenOn == false) ? false : (a.screenOn ?? b.screenOn)
        let thermal = [a.thermal, b.thermal].compactMap { $0 }.max()
        return (screen, thermal)
    }

    /// Why the row's timing doesn't count ("screen-off", "thermal-<n>"), or nil when it does.
    public static func reason(screenOn: Bool?, thermalStatus: Int?) -> String? {
        if screenOn == false { return "screen-off" }
        if let t = thermalStatus, t >= thermalSevere { return "thermal-\(t)" }
        return nil
    }
}
