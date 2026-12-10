import Foundation
import Testing
@testable import BoarModels

/// A pack description over 120 characters shows cut at a word, with "... more" (port of PackDescriptionTest.kt, adam, Dec 7).
@Suite struct PackDescriptionTests {
    let catalog = try! Catalog.bundled()

    @Test func shortTextIsUnchangedWithNoCut() {
        #expect(PackDescription.cut("Animals, plants and ecosystems from English Wikipedia.") == nil)
        #expect(PackDescription.cut(String(repeating: "x", count: 120)) == nil)
        #expect(PackDescription.cut("") == nil)
    }

    @Test func theCutEndsAtAWordBoundaryAtOrUnder120Characters() throws {
        let text = "Film, music, literature, painting and architecture from English Wikipedia: artists, bands, actors, books, films and famous buildings."
        let cut = try #require(PackDescription.cut(text))
        #expect(cut == "Film, music, literature, painting and architecture from English Wikipedia: artists, bands, actors, books, films and")
        #expect(cut.utf16.count <= 120)
    }

    @Test func theCutDropsATrailingCommaKeepsAFullStop() {
        let lusophone = "Official law texts of Brazil, Portugal, Mozambique and Timor-Leste: constitutions, civil and penal codes, labour law, and statutes on children."
        #expect(PackDescription.cut(lusophone) == "Official law texts of Brazil, Portugal, Mozambique and Timor-Leste: constitutions, civil and penal codes, labour law")
        let core = "The general encyclopedia in Portuguese: about 51,000 Portuguese Wikipedia articles covering every major subject. Each article up to 6,000 characters."
        #expect(PackDescription.cut(core) == "The general encyclopedia in Portuguese: about 51,000 Portuguese Wikipedia articles covering every major subject. Each")
    }

    @Test func aWordLongerThanTheLimitIsCutAtTheLimit() {
        #expect(PackDescription.cut(String(repeating: "y", count: 130)) == String(repeating: "y", count: 120))
    }

    @Test func noCutSplitsAWordInAnyCatalogDescription() throws {
        for p in catalog.corpusCatalog {
            let d = p.description
            guard let cut = PackDescription.cut(d) else { continue }
            #expect(cut.utf16.count <= 120 && !cut.isEmpty, "\(p.id)")
            #expect(d.hasPrefix(cut), "\(p.id)")
            // The next character after the cut (or after the dropped punctuation) starts a new word.
            let first = try #require(d.dropFirst(cut.count).first)
            #expect(first == " " || ",;:".contains(first), "\(p.id)")
        }
    }
}
