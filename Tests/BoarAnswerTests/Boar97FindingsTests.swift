import Foundation
import Testing

/// Android's Boar97FindingsTest (CodeRabbit's findings on PR #127, logged on BOAR-97): an engine change unloaded the
/// model even if an answer started between the wait and the unload. Read from the source, as the other wiring tests do.
struct Boar97FindingsTests {
    @Test func anEngineChangeNeverUnloadsAModelThatIsAnswering() throws {
        let services = try AppSource.text("App/Sources/Services/BoarServices.swift")
        let reload = try AppSource.slice(services, after: "func reloadForTweaks() {", before: "\n    }\n")
        #expect(reload.contains("host.settingsChanged()"))
        // Stop and wait first, then unload only if the host is still idle.
        let stop = try #require(reload.range(of: "answers.stopAndWait()"))
        let unload = try #require(reload.range(of: "host.unload(onlyIfIdle: true)"))
        #expect(stop.lowerBound < unload.lowerBound)
        let host = try AppSource.text("App/Sources/Services/SessionHost.swift")
        #expect(host.contains("func unload(onlyIfIdle: Bool = false) async {"))
        #expect(host.contains("if onlyIfIdle, await self.answering { return }"))
    }
}
