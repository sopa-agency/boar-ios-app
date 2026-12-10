import Testing
@testable import BoarModels

/// The knowledge-pack list's All / PT / EN filter (port of PackLanguageTest.kt).
@Suite struct PackLanguageTests {
    let catalog = try! Catalog.bundled()

    private func pack(_ id: String, _ language: String?) -> CatalogAsset {
        CatalogAsset(id: id, kind: .corpus, label: id, filename: "corpus/\(id).sqlite", sizeBytes: 1, sha256: "", sourceUrl: "u",
                     license: "l", description: "d", required: false, language: language)
    }

    var items: [CatalogAsset] { [pack("a", "en"), pack("b", "pt"), pack("c", "en"), pack("d", nil)] }

    @Test func allKeepsEveryPackInItsOrder() {
        #expect(PackLanguage.apply(items, .all).map(\.id) == ["a", "b", "c", "d"])
    }

    @Test func ptKeepsOnlyThePortuguesePacks() {
        #expect(PackLanguage.apply(items, .pt).map(\.id) == ["b"])
    }

    @Test func enKeepsOnlyTheEnglishPacksInTheirOrder() {
        #expect(PackLanguage.apply(items, .en).map(\.id) == ["a", "c"])
    }

    @Test func everyCorpusEntryInTheCatalogHasALanguageAndItMatchesThePack() {
        #expect(!catalog.corpusCatalog.isEmpty)
        for p in catalog.corpusCatalog {
            #expect(p.language == "en" || p.language == "pt", "\(p.id) - \(p.language ?? "nil")")
            // The id names the pack's language too (-en-, -pt-); the app reads the field, the test checks they agree.
            #expect(p.id.contains("-\(p.language ?? "?")-"), "\(p.id) - \(p.language ?? "nil")")
        }
    }

    // Since Dec 8 one answer model has a language: LFM3-1.7B-BR, setup's pick in Portuguese (PortugueseModelTests).
    @Test func modelsCarryNoLanguageExceptThePortugueseAnswerModel() {
        for m in catalog.models where m.kind != .corpus && m.id != "lfm3-1.7b-br-q4km" { #expect(m.language == nil, "\(m.id)") }
        #expect(catalog.byId("lfm3-1.7b-br-q4km")?.language == "pt")
    }

    @Test func theCatalogHasPacksInBothLanguages() {
        #expect(!PackLanguage.apply(catalog.corpusCatalog, .pt).isEmpty)
        #expect(!PackLanguage.apply(catalog.corpusCatalog, .en).isEmpty)
    }
}
