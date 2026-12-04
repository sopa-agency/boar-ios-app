import XCTest

/// VoiceOver reads a Settings row by its title, never by the name of its icon (`hand.tap.fill`, `boar.delete`).
final class SettingsAccessibilityUITests: BoarUITestCase {
    func testRowsAreReadByTitle() {
        launch(screen: "settings")
        XCTAssertTrue(app.navigationBars[L("Settings")].waitForExistence(timeout: 5), "Settings didn't open")

        // The switch's label is its title alone.
        let haptics = reveal(toggle("Haptics"), "Haptics switch")
        XCTAssertEqual(haptics.label, L("Haptics"))
        // Another switch and a menu picker.
        XCTAssertEqual(reveal(toggle("Show speed while answering"), "Show speed switch").label, L("Show speed while answering"))
        let theme = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", L("Theme"))).firstMatch
        XCTAssertTrue(reveal(theme, "Theme picker").label.hasPrefix(L("Theme")))

        // The Chat history row's button is read by its word, not a glyph.
        XCTAssertEqual(reveal(app.buttons["settings.clearHistory"].firstMatch, "Chat history Delete button").label, L("Delete"))

        // Nothing on the page is labelled with an icon's name.
        var leaks: [String] = []
        for element in app.descendants(matching: .any).allElementsBoundByIndex where element.exists {
            let label = element.label
            if label.hasPrefix("boar.") || label.hasSuffix(".fill") || label.contains(".fill ") {
                leaks.append("\(element.elementType.rawValue): \(label)")
            }
        }
        XCTAssertTrue(leaks.isEmpty, "icon names read as labels:\n" + leaks.joined(separator: "\n"))
    }
}
