import BoarCore
import Foundation
import Testing

@testable import BoarAnswer

/// adam, Dec 8: "maybe we need to upgrade how we measure". Every run writes what it ran on (RunManifest) and every phone row
/// says whether its timing counts (RowValidity). Port of Android's RunManifestTest and EvalPageExtrasTest (2.2.0).
struct RunManifestTests {
    private let m = RunManifest(
        runId: "eval-1", kind: RunManifest.phone, createdAt: 1, appVersion: "2.2.0", buildCommit: "abc12345",
        device: "Apple iPhone17,1", totalRamBytes: 8_000_000_000,
        models: [.init(id: "lfm3-1.7b-br-q4km", file: "lfm3.gguf", sizeBytes: 1_115_637_248, sha256: "2e86")],
        packs: [.init(id: "local-wiki-core-pt-6000c-r2-2026.12", file: "wiki-core-pt-6000c-r2-2026.12.sqlite", sizeBytes: 10, sha256: nil)],
        searchModel: .init(id: "granite-r2", file: "embedding.gguf", sizeBytes: 115, sha256: "beef"),
        styles: ["succinct"], creativity: "balanced", temperature: 0.3, questionSets: ["portuguese-v1"])

    @Test func aManifestRoundTripsThroughItsFile() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "manifest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let f = m.write(to: dir)
        #expect(f.lastPathComponent == "eval-1.manifest.json")
        #expect(RunManifest.read(f) == m)
    }

    @Test func aManifestNamesWhatAComparisonMustMatch() {
        #expect(m.schema == RunManifest.schemaVersion)
        let key = m.comparisonKey()
        #expect(key.contains("phone"))
        #expect(key.contains("local-wiki-core-pt-6000c-r2-2026.12"))
        #expect(key.contains("balanced"))
        var other = m
        other.runId = "eval-2"
        other.models = []
        #expect(key == other.comparisonKey())
        other = m
        other.kind = RunManifest.desktop
        #expect(key != other.comparisonKey())
        other = m
        other.packs = []
        #expect(key != other.comparisonKey())
    }

    @Test func aRowsTimingCountsOnlyWithTheScreenOnAndThePhoneNotHot() {
        #expect(RowValidity.timingValid(screenOn: true, thermalStatus: 0))
        #expect(RowValidity.timingValid(screenOn: true, thermalStatus: 2))
        #expect(!RowValidity.timingValid(screenOn: false, thermalStatus: 0))
        #expect(!RowValidity.timingValid(screenOn: true, thermalStatus: 3))
        // Unknown (an older run): counts.
        #expect(RowValidity.timingValid(screenOn: nil, thermalStatus: nil))
        #expect(RowValidity.reason(screenOn: true, thermalStatus: 1) == nil)
        #expect(RowValidity.reason(screenOn: false, thermalStatus: 0) == "screen-off")
        #expect(RowValidity.reason(screenOn: true, thermalStatus: 3) == "thermal-3")
    }

    @Test func aRowReadTwiceKeepsTheWorseReadingAScreenOffAtItsStartIncluded() {
        let a = RowValidity.worst((false, 1), (true, 3))
        #expect(a.screenOn == false && a.thermal == 3)
        let b = RowValidity.worst((true, 2), (true, 0))
        #expect(b.screenOn == true && b.thermal == 2)
        let c = RowValidity.worst((nil, nil), (nil, nil))
        #expect(c.screenOn == nil && c.thermal == nil)
    }

    @Test func aRunWithoutTheKnowledgeBaseIsNotComparedWithOneThatSearchedIt() {
        var a = m, b = m
        a.knowledgeBase = true
        b.knowledgeBase = false
        #expect(a.comparisonKey() != b.comparisonKey())
    }

    @Test func theScorecardsTimesLeaveOutRowsWhoseTimingDoesntCount() {
        func row(_ s: String) -> JSONValue { JSONValue(jsonString: s)! }
        let rows = [
            row(#"{"queryId":"a","modelId":"m1","style":"succinct","outcome":"success","ttftMs":1000,"totalLatencyMs":8000}"#),
            row(#"{"queryId":"b","modelId":"m1","style":"succinct","outcome":"success","ttftMs":900000,"totalLatencyMs":1000000,"timingValid":false}"#),
            row(#"{"queryId":"c","modelId":"m1","style":"succinct","outcome":"success","ttftMs":3000,"totalLatencyMs":10000,"timingValid":true}"#),
        ]
        let card = Scorecard.of(rows, topics: [:], previous: nil)
        let line = card.models.first
        #expect(line?.answers == 3)
        #expect(line?.firstWordMs == 2000)
        #expect(line?.wholeAnswerMs == 9000)
    }

    @Test func theRunnerWritesAManifestAndEveryRowItsValidity() throws {
        let run = try AppSource.text("App/Features/Evaluation/EvalRunner.swift")
        #expect(run.contains("RunManifest("))
        #expect(run.contains("kind: RunManifest.phone"))
        #expect(run.contains("\"timingValid\""))
        #expect(run.contains("\"screenOn\""))
        // Only the packs the search opened.
        let write = try AppSource.slice(run, after: "private func writeManifest(", before: "\n    }\n")
        #expect(write.contains("services.packs.open("))
        #expect(!write.contains("contentsOfDirectory"))
    }

    @Test func aRunningEvaluationShowsTheVitalsInTheUsersLanguageAndSavedRunsDeleteAfterAsking() throws {
        #expect(try AppSource.text("App/Features/Evaluation/EvalRunScreen.swift").contains("EvalVitalsSection()"))
        let vitals = try AppSource.text("App/Features/Evaluation/EvalLogSection.swift")
        #expect(vitals.contains("Text(\"peak: \\(Text(Self.heatWord(peakHeat)))\")"))
        for key in ["Normal heat", "Warm", "Hot · slowing down", "Too hot · slowing down hard", "peak: %@", "RAM %@ GB free for BOAR of %@ GB"] {
            #expect(try AppSource.portuguese(key) != nil, "\(key)")
        }
        // Apple's piece for the delete icon: a swipe and the context menu, both asking first (EvaluationScreen's dialog).
        let home = try AppSource.text("App/Features/Evaluation/EvalHome.swift")
        #expect(home.contains(".swipeActions {"))
        #expect(home.contains("confirmDelete = run.runId"))
        #expect(try AppSource.text("App/Features/Evaluation/EvaluationScreen.swift").contains(".confirmationDialog(\"Delete this run?\""))
    }
}
