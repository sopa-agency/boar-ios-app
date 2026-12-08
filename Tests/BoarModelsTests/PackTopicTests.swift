import Foundation
import Testing
@testable import BoarModels

/// Topic pills in setup and the topic filter in Knowledge (port of PackTopicTest.kt, adam, Dec 7).
@Suite struct PackTopicTests {
    let catalog = try! Catalog.bundled()

    @Test func aPacksTopicIsItsIdWithoutScopeLanguageDepthAndModel() {
        #expect(PackTopic.key("wiki-arts-en-topic-r2") == "arts")
        #expect(PackTopic.key("mixed-home-diy-en-topic-r2") == "home-diy")
        #expect(PackTopic.key("wiki-vida-pratica-pt-topic-r2") == "vida-pratica")
        #expect(PackTopic.key("law-lusophone-pt-topic-r2") == "lusophone")
        #expect(PackTopic.key("qwen3-4b") == nil)
    }

    @Test func theEncyclopediaPacksShareOneTopicGeneral() {
        for id in ["wiki-essential-en-5500c-r2", "wiki-vital5-en-5500c-r2", "wiki-core-pt-6000c-r2"] {
            #expect(PackTopic.key(id) == PackTopic.general)
        }
    }

    @Test func setupOffersTheTopicPacksOfTheUsersLanguageAndNoneOfTheEncyclopediaPacks() {
        let en = PackTopic.offered(catalog, language: "en").map(\.id)
        let pt = PackTopic.offered(catalog, language: "pt-BR").map(\.id)
        #expect(!en.isEmpty && !pt.isEmpty)
        #expect(en.allSatisfy { catalog.byId($0)?.language == "en" })
        #expect(pt.allSatisfy { catalog.byId($0)?.language == "pt" })
        #expect(en.contains("wiki-arts-en-topic-r2") && pt.contains("wiki-arts-pt-topic-r2"))
        for id in en + pt { #expect(PackTopic.key(id) != PackTopic.general, "\(id)") }
        // A language without packs gets the English ones; unknown too.
        #expect(PackTopic.offered(catalog, language: "de").map(\.id) == en)
        #expect(PackTopic.offered(catalog, language: nil).map(\.id) == en)
    }

    @Test func aPillShowsTheTitleWithoutItsLanguage() {
        #expect(PackTopic.shortTitle("Arts, literature & music (English)") == "Arts, literature & music")
        #expect(PackTopic.shortTitle("Artes, literatura e música (inglês)") == "Artes, literatura e música")
        #expect(PackTopic.shortTitle("History") == "History")
    }

    @Test func theTopicFilterKeepsThePacksOfOneTopicNilKeepsAll() {
        let packs = catalog.corpusCatalog
        #expect(PackTopic.filter(packs, topic: nil).map(\.id) == packs.map(\.id))
        #expect(PackTopic.filter(packs, topic: "arts").map(\.id).sorted() == ["wiki-arts-en-topic-r2", "wiki-arts-pt-topic-r2"])
        #expect(Set(PackTopic.filter(packs, topic: PackTopic.general).map(\.id)) == ["wiki-essential-en-5500c-r2", "wiki-vital5-en-5500c-r2", "wiki-core-pt-6000c-r2"])
        // Several topics at once; none keeps all.
        #expect(PackTopic.filter(packs, topics: ["arts", "sports"]).map(\.id).sorted()
            == ["wiki-arts-en-topic-r2", "wiki-arts-pt-topic-r2", "wiki-sports-en-topic-r2", "wiki-sports-pt-topic-r2"])
        #expect(PackTopic.filter(packs, topics: []).map(\.id) == packs.map(\.id))
        // The pills, one per topic in catalog order, general first.
        let keys = PackTopic.keys(packs)
        #expect(keys.first == PackTopic.general)
        #expect(Array(NSOrderedSet(array: keys)) as? [String] == keys)
        #expect(keys.contains("arts") && keys.contains("sports"))
    }

    @Test func packLanguageFollowsThePrimarySubtag() {
        #expect(PackTopic.packLanguage("pt") == "pt")
        #expect(PackTopic.packLanguage("pt-BR") == "pt")
        #expect(PackTopic.packLanguage("pt_PT") == "pt")
        #expect(PackTopic.packLanguage("en-GB") == "en")
        #expect(PackTopic.packLanguage(nil) == "en")
    }
}
