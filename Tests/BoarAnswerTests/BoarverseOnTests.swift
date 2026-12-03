import Testing

/// Android BoarverseOnTest (88fe258b; adam, Nov 28: "boarverse as on/off on display theme can be hidden. on by default").
@Suite struct BoarverseOnTests {
    @Test func theSwitchIsHiddenAndBoarverseIsOn() throws {
        let vault = try AppSource.text("App/Sources/Services/TruffleVault.swift")
        #expect(vault.contains("nonisolated static let switchShown = false"))
        // Hidden: on for everyone in builds with Boar Labs; shown again, its saved choice, on by default. Never in Simple.
        #expect(vault.contains("available && (!switchShown || (stored ?? true))"))
        #expect(vault.contains("LabsBuild.experimental && !Edition.isSimple"))
        #expect(vault.contains("_enabled = on"))
        // The first frames read the same rule, and Display shows the switch only while it's shown.
        #expect(try AppSource.text("App/Sources/Model/AppModel.swift").contains("TruffleVault.isOn(stored:"))
        let display = try AppSource.text("App/Features/Settings/SettingsDisplaySection.swift")
        #expect(display.components(separatedBy: "TruffleVault.switchShown, TruffleVault.available").count == 3, "switch and its note")
    }
}
