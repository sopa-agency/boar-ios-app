import BoarCore
import Testing

/// The app target has no unit tests, so these read its source (the Kotlin tests read VoiceInput.kt and BoarServices.kt).
struct VoiceReloadWiringTests {
    @Test func theFallbackRunsOnlyWhileItsSessionIsCurrent() throws {
        // The controller's wiring: the fallback runs only while its session is current; stop, cancel and start move it on.
        let c = try AppSource.text("App/Features/Voice/VoiceInputController.swift")
        #expect(c.contains("if sessions.isCurrent(session), !Task.isCancelled { state = .preparing; continue retry }"))
        #expect(c.contains("try? await Task.sleep(for: .milliseconds(VoiceStop.retryDelayMs))"))
        #expect(c.contains("VoiceStop.recognizerLanguage(languageId(), phoneTag: VoiceTranscriber.deviceTag)"))
        for fn in ["func stop() {", "func cancel() {"] {
            #expect(try #require(c.components(separatedBy: fn).dropFirst().first).prefix(60).contains("sessions.next()"), "\(fn)")
        }
        #expect(try #require(c.components(separatedBy: "func start(").dropFirst().first).contains("let session = sessions.next()"))
    }

    @Test func theHostMarksTheChangeBeforeWaitingAndReloadsAtTheNextLoad() throws {
        let tweaks = try AppSource.text("App/Features/Settings/EngineTweaksScreen.swift")
        #expect(tweaks.contains("services.reloadForTweaks()"))
        let services = try AppSource.text("App/Sources/Services/BoarServices.swift")
        #expect(services.contains("host.settingsChanged()\n        Task {\n            if await answers.stopAndWait() { await host.unload(onlyIfIdle: true) }"))
        let host = try AppSource.text("App/Sources/Services/SessionHost.swift")
        #expect(host.contains("settingsChanged: staleSettings.withLock { $0 }, answering: observed?.isGenerating == true"))
        let load = try #require(host.components(separatedBy: "private func doLoad(").dropFirst().first).components(separatedBy: "await closeAll()").first ?? ""
        #expect(load.contains("staleSettings.withLock { $0 = false }"))
        #expect(try #require(host.components(separatedBy: "private func closeAll() async {").dropFirst().first).prefix(80).contains("staleSettings.withLock { $0 = false }"))
        #expect(host.contains("if onlyIfIdle, await self.answering { return }"))
    }
}
