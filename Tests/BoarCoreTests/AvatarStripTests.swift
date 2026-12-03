import Testing
@testable import BoarCore

/// Android AvatarStripTest: Boar Avatars merged into Display & theme, a few avatars and a last box that opens them all.
@Suite struct AvatarStripTests {
    let known = ["a", "b", "c", "d", "e", "f"]

    @Test func thePlainBoarTheOneWornThenTheLatestUpToMax() {
        let unlocked: [String: Int64] = ["a": 1, "b": 5, "c": 3, "d": 9, "e": 7]
        #expect(AvatarStrip.pick(unlocked: unlocked, known: known, equipped: nil, max: 4) == [nil, "d", "e", "b"])
        #expect(AvatarStrip.pick(unlocked: unlocked, known: known, equipped: "a", max: 4) == [nil, "a", "d", "e"])
        // Nothing unlocked: only BOAR (the last box still opens the page).
        #expect(AvatarStrip.pick(unlocked: [:], known: known, equipped: nil) == [nil])
        // An id without art, or a worn one no longer unlocked, isn't shown.
        #expect(AvatarStrip.pick(unlocked: ["zz": 9, "b": 1], known: known, equipped: "c") == [nil, "b"])
    }

    @Test func theLimitNeverDropsBelowTheBoar() {
        #expect(AvatarStrip.pick(unlocked: ["a": 1], known: known, equipped: nil, max: 0) == [nil])
        #expect(AvatarStrip.pick(unlocked: ["a": 1, "b": 2], known: known, equipped: nil, max: 2) == [nil, "b"])
    }

    /// adam, 27 Nov (2fd000e0): ten avatars before All, in a row that scrolls sideways (the row: SettingsWiringTests).
    @Test func tenAvatarsBeforeAll() {
        #expect(AvatarStrip.max == 10)
        let many = Dictionary(uniqueKeysWithValues: (1...15).map { ("x\($0)", Int64($0)) })
        let strip = AvatarStrip.pick(unlocked: many, known: Array(many.keys), equipped: nil)
        #expect(strip.count == 10)
        #expect(Array(strip.prefix(3)) == [nil, "x15", "x14"])
    }
}
