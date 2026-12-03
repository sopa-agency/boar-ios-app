import Testing

@testable import BoarModels

/// android ResidentReloadTest: an engine setting changed while an answer was written reloads at the next idle load.
struct ResidentReloadTests {
    private func needed(sameFile: Bool = true, loaded: Bool = true, repack: Bool = false, sameEngine: Bool = true, settingsChanged: Bool = false, answering: Bool = false) -> Bool {
        ResidentReload.needed(sameFile: sameFile, loaded: loaded, repack: repack, sameEngine: sameEngine, settingsChanged: settingsChanged, answering: answering)
    }

    @Test func theLoadedModelIsReusedWhenNothingChanged() { #expect(!needed()) }

    @Test func anotherFileNoModelARepackOrAnotherEngineLoadsAgain() {
        #expect(needed(sameFile: false)); #expect(needed(loaded: false)); #expect(needed(repack: true)); #expect(needed(sameEngine: false))
    }

    @Test func aSettingChangedWhileItAnsweredReloadsAtTheNextLoadNeverUnderAnAnswer() {
        #expect(needed(settingsChanged: true))
        #expect(!needed(settingsChanged: true, answering: true))
    }
}
