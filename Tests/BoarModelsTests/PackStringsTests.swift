import Foundation
import Testing
@testable import BoarModels

/// The app's Localizable.xcstrings carries every pack's label and description in English and Portuguese
/// (android strings_native pack text, Dec 7), read here straight from the file so a missing one fails the package tests.
@Suite struct PackStringsTests {
    let catalog = try! Catalog.bundled()
    let strings: [String: [String: String]] = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("App/Resources/Localizable.xcstrings")
        let root = try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let all = root["strings"] as! [String: [String: Any]]
        var out: [String: [String: String]] = [:]
        for (key, entry) in all where key.hasPrefix("packs.") {
            var langs: [String: String] = [:]
            for (lang, loc) in (entry["localizations"] as? [String: [String: [String: String]]]) ?? [:] {
                if let v = loc["stringUnit"]?["value"] { langs[lang] = v }
            }
            out[key] = langs
        }
        return out
    }()

    @Test func everyPackHasALabelAndDescriptionInBothLanguages() {
        #expect(catalog.corpusCatalog.count == 23)
        for pack in catalog.corpusCatalog {
            for field in ["label", "description"] {
                let langs = strings["packs.\(pack.id).\(field)"]
                #expect(langs?["en"]?.isEmpty == false, "\(pack.id) \(field) en")
                #expect(langs?["pt"]?.isEmpty == false, "\(pack.id) \(field) pt")
            }
        }
    }

    @Test func noStringIsLeftForAPackThatIsNotInTheCatalog() {
        let ids = Set(catalog.corpusCatalog.map(\.id))
        for key in strings.keys {
            let id = key.dropFirst("packs.".count).split(separator: ".").dropLast().joined(separator: ".")
            #expect(ids.contains(id), "\(key)")
        }
    }

    @Test func descriptionsAreShortPlainSentences() {
        for (key, langs) in strings where key.hasSuffix(".description") {
            for (lang, text) in langs {
                #expect(text.count <= 150, "\(key) \(lang) is \(text.count) characters")
                #expect(!text.contains(":") && !text.contains("(") && !text.contains("["), "\(key) \(lang)")
                #expect(text.range(of: #"\d[\d.,]*\s*(articles|artigos)"#, options: .regularExpression) == nil, "\(key) \(lang) counts articles")
            }
        }
    }
}
