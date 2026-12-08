@testable import BoarCore
import Foundation
import Testing

/// Android's AvatarRulesTest (27173d54, 4f8b992d; adam, Dec 7-8): the first open after setup unlocked several avatars with
/// nothing done and Tactical came free to everyone. Now nothing is free, packs count only once added after setup, answers
/// unlock in smaller steps, and plugins unlock three avatars of their own.  The tests Android writes by reading its
/// Kotlin sources are in BoarAnswerTests/AvatarWiringTests.
struct AvatarRulesTests {
    let day = Vault.Day(year: 2026, month: 12, day: 8)

    private func fresh(_ facts: Vault.Facts, _ state: Vault.State = Vault.State()) -> [String] {
        Vault.apply(state, facts: facts, today: day, now: 1).fresh
    }

    @Test func aFreshInstallUnlocksNoAvatar() {
        #expect(fresh(Vault.Facts()).isEmpty)
        #expect(Vault.rules.allSatisfy { $0.rule != .ALWAYS })
    }

    @Test func thePacksSetupDownloadsUnlockNothingPacksAddedLaterUnlockTotemThenTensor() {
        #expect(fresh(Vault.Facts(packs: 4)).isEmpty)
        #expect(fresh(Vault.Facts(addedPacks: 1)) == ["totem"])
        #expect(Set(fresh(Vault.Facts(addedPacks: 2))) == ["moe", "totem"])
    }

    @Test func answersUnlockAt1_5_15_30_50_100And500() {
        let ladder = [(1, "mascot"), (5, "cosmo"), (15, "solarpunk"), (30, "planter"), (50, "hammock"), (100, "ethereal"), (500, "sovereign")]
        for (n, id) in ladder {
            #expect(fresh(Vault.Facts(answers: n)).contains(id), "\(id) at \(n)")
            #expect(!fresh(Vault.Facts(answers: n - 1)).contains(id), "\(id) before \(n)")
        }
        #expect(Set(fresh(Vault.Facts(answers: 500))) == Set(ladder.map(\.1)))
    }

    @Test func aFirstPluginAnswerUnlocksTacticalThreeDifferentPluginsSnowADrawingAtomic() {
        #expect(fresh(Vault.Facts(pluginAnswers: 1, plugins: ["calc"])) == ["tactical"])
        #expect(!fresh(Vault.Facts(pluginAnswers: 5, plugins: ["calc", "lunar"])).contains("snow"))
        #expect(fresh(Vault.Facts(pluginAnswers: 3, plugins: ["calc", "lunar", "pulse"])).contains("snow"))
        #expect(fresh(Vault.Facts(drawings: 1)) == ["atomic"])
    }

    @Test func aPluginAnswerCountsOncePerPlugin() {
        var f = Vault.Facts()
        for id in ["calc", "calc", "lunar", nil] as [String?] { f = Vault.pluginAnswered(f, id) }
        #expect(f.pluginAnswers == 3)
        #expect(f.plugins == ["calc", "lunar"])
    }

    @Test func onlyDesignersDrawingCountsAsAPluginAnswerNotItsOffOrRefusedLines() {
        #expect(Vault.countsAsPlugin("designer-draw"))
        #expect(Vault.countsAsPlugin("calculator-battery"))
        for t in ["designer-off", "designer-no-model", "designer-no-engine", "designer-refused"] {
            #expect(!Vault.countsAsPlugin(t), "\(t)")
        }
    }

    @Test func theNewFactsRoundTripAndAVaultStoredBeforeThemStillLoads() {
        let s = Vault.State(facts: Vault.Facts(addedPacks: 2, pluginAnswers: 4, plugins: ["calc", "lunar"], drawings: 1))
        #expect(Vault.fromJson(Vault.toJson(s)) == s)
        let old = Vault.fromJson(#"{"facts":{"answers":12,"packs":3},"unlocked":{"cosmo":5}}"#)
        #expect(old.facts.addedPacks == 0 && old.facts.plugins.isEmpty && old.facts.packs == 3)
    }
}
