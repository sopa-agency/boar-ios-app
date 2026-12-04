import Foundation
import Testing

/// Android NoOldSettingsPathsTest (t9 1945, 2.1.0): no text the user reads names Settings › Advanced tweaks, Settings ›
/// Experimental or a profile: not the String Catalog (English keys and Portuguese) and not the guide BOAR answers from.
@Suite struct NoOldSettingsPathsTests {
    private let old = try! Regex("(?i)Advanced tweaks|Ajustes avançados|Ajustes avanzados|› *Experimental|Pro profile|perfil Pro")

    @Test func noUserVisibleStringNamesAdvancedTweaksSettingsExperimentalOrAProfile() throws {
        let catalog = try #require(JSONSerialization.jsonObject(with: Data(AppSource.text("App/Resources/Localizable.xcstrings").utf8)) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: Any])
        var bad: [String] = []
        for (key, entry) in strings {
            let unit = (((entry as? [String: Any])?["localizations"] as? [String: Any])?["pt"] as? [String: Any])?["stringUnit"] as? [String: Any]
            let pt = unit?["value"] as? String ?? ""
            if key.contains(old) || pt.contains(old) { bad.append(key) }
        }
        for g in ["boar-guide-en.md", "boar-guide-pt.md"] where try AppSource.text("App/Resources/Data/\(g)").contains(old) {
            bad.append("guide \(g)")
        }
        #expect(bad.isEmpty, "\(bad)")
    }
}
