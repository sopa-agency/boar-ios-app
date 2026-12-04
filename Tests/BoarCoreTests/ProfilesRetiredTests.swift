import Foundation
import Testing
@testable import BoarCore

/// Android ProfilesRetiredTest (2.1.0, BOAR-81): no more profiles. A one-time migration at the first launch keeps
/// everyone's behaviour as it was: below Pro the seven paused Pro values were not in effect, so they go; on Pro they were,
/// so they stay. Android's `sourcesLayout` and `showDrawerStats` have no iOS setting: their keys are checked in the store.
/// The Kotlin case about a settings file that can't be read has no counterpart (the iOS stores never report one); the
/// source checks (no `proActive`, run before anything reads a setting) are in BoarAnswerTests/ProfilesRetiredWiringTests.
@Suite struct ProfilesRetiredTests {
    let tweak = EngineTweaks(threads: 2)

    func folder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("boar-retired-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("settings.json")
    }

    /// An install as 2.0.0 left it: a model chosen, `profile` stored, every paused Pro value set.
    func install(_ profile: String?, allPro: Bool = true, model: Bool = true) throws -> URL {
        let f = try folder()
        let pro = !allPro ? "" :
            #""engineTweaks":{"threads":2},"adaptiveRoutingEnabled":true,"showLiveStats":true,"freeMemoryAfterMinutes":10,"# +
            #""sourcesLayout":"above","showDrawerStats":true,"debugLogEnabled":true,"#
        let text = "{" + pro + (profile.map { #""userProfile":"\#($0)","# } ?? "") +
            (model ? #""activeModelId":{"llm":"qwen3-1.7b"},"# : "") + #""themeId":"moonlight","stagedQuotes":false}"#
        try text.write(to: f, atomically: true, encoding: .utf8)
        return f
    }

    func open(_ f: URL) -> AppSettings { AppSettings(store: JSONFileKeyValueStore(url: f)) }

    func expectProValuesGone(_ s: AppSettings) {
        #expect(s.engineTweaks.isAuto); #expect(!s.adaptiveRoutingEnabled); #expect(!s.showLiveStats)
        #expect(s.freeMemoryAfterMinutes == nil); #expect(!s.debugLogEnabled)
        for k in AppSettings.pausedProKeys { #expect(s.raw()[k] == nil, "\(k)") }
    }

    @Test func belowProTheSevenPausedValuesGoSoTheChatStaysOnAutoAsItWas() throws {
        for p in ["simple", "explorer"] {
            let f = try install(p)
            open(f).retireProfiles()
            let s = open(f)
            expectProValuesGone(s)
            // Everything else is kept, Staged quotes' stored off too (it held in every profile).
            #expect(s.themeId == "moonlight"); #expect(!s.stagedQuotes); #expect(s.profilesRetired)
        }
    }

    @Test func onProEveryValueStaysInEffectTechnicalDetailsOnAsProHadThem() throws {
        let f = try install("pro")
        open(f).retireProfiles()
        let s = open(f)
        #expect(s.engineTweaks == tweak); #expect(s.adaptiveRoutingEnabled); #expect(s.showLiveStats)
        #expect(s.freeMemoryAfterMinutes == 10); #expect(s.raw()["sourcesLayout"]?.stringValue == "above")
        #expect(s.raw()["showDrawerStats"]?.boolValue == true); #expect(s.debugLogEnabled)
        // Pro with nothing stored for technical details had them on (Pro's default): written on.
        let g = try install("pro", allPro: false)
        open(g).retireProfiles()
        #expect(open(g).showLiveStats); #expect(open(g).raw()["showLiveStats"]?.boolValue == true)
    }

    @Test func anInstallFromBeforeProfilesHadEverythingInEffectAndKeepsIt() throws {
        let f = try install(nil)
        open(f).retireProfiles()
        let s = open(f)
        #expect(s.engineTweaks == tweak); #expect(s.showLiveStats); #expect(s.debugLogEnabled)
    }

    @Test func aFreshInstallGetsTheNewDefaultTechnicalDetailsOff() throws {
        let f = try folder()
        open(f).retireProfiles()
        let s = open(f)
        #expect(!s.showLiveStats); #expect(s.engineTweaks.isAuto); #expect(s.profilesRetired)
        #expect(!open(try folder()).showLiveStats)
        #expect(!AppSettings(store: InMemoryKeyValueStore()).showLiveStats)
    }

    @Test func itRunsOnceATweakSetAfterItHoldsForEveryoneWhateverProfileWasStored() throws {
        let f = try install("simple", allPro: false)
        open(f).retireProfiles()
        open(f).engineTweaks = tweak
        open(f).retireProfiles()
        // No profile gates a value any more: what is stored is what counts.
        #expect(open(f).engineTweaks == tweak)
        open(f).showLiveStats = true
        #expect(open(f).showLiveStats)
    }

    @Test func theSevenPausedValuesAreTheOnesReadAsDefaultsBelowProBefore() {
        #expect(Set(AppSettings.pausedProKeys) == ["engineTweaks", "adaptiveRoutingEnabled", "showLiveStats", "freeMemoryAfterMinutes",
                                                   "sourcesLayout", "showDrawerStats", "debugLogEnabled"])
    }

    @Test func anInstallFromBeforeProfilesWithSettingsButNoModelChosenKeepsTechnicalDetailsOn() throws {
        let f = try install(nil, allPro: false, model: false)
        open(f).retireProfiles()
        #expect(open(f).showLiveStats)
    }
}
