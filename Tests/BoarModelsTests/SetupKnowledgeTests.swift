import Foundation
import Testing
@testable import BoarModels

/// Setup's knowledge step (port of SetupKnowledgeTest.kt, spec §7): the Encyclopedia without asking when it fits; the real
/// difference when it doesn't. The Kotlin source-reading checks of the screen are SetupFlowTests (app) and the strings test.
@Suite struct SetupKnowledgeTests {
    let catalog = try! Catalog.bundled()
    private func packs(_ tier: String) -> [CatalogAsset] { catalog.tier(tier)!.corpusPackIds.compactMap(catalog.byId) }

    @Test func withRoomForTheEncyclopediaThereIsNoChoice() {
        #expect(SetupKnowledge.skipChoice(encyclopediaShortfall: 0))
        #expect(!SetupKnowledge.skipChoice(encyclopediaShortfall: 1))
        #expect(!SetupKnowledge.skipChoice(encyclopediaShortfall: nil))
    }

    @Test func theEncyclopediaAddsExactlyTheWikipediaPackAsTheCatalogSizesIt() {
        let extra = SetupKnowledge.extraBytes(essential: packs("full"), encyclopedia: packs("encyclopedia"))
        #expect(extra == catalog.byId("wiki-vital5-en-5500c-r2")!.sizeBytes)
        // The r2 Vital Articles pack (whole articles up to 5,500 characters, gap-filled Dec 6): about 405 MB.
        #expect((380_000_000...430_000_000).contains(extra))
    }

    @Test func forAPortugueseUserTheEncyclopediaAddsThePortugueseCoreAndNotTheEnglishCore() {
        let pt = catalog.tier("encyclopedia")!.packIdsFor("pt").compactMap(catalog.byId)
        #expect(SetupKnowledge.extraBytes(essential: packs("full"), encyclopedia: pt) == catalog.byId("wiki-core-pt-6000c-r2")!.sizeBytes)
    }

    @Test func aPackagesSizeIsItsPacksAloneWithoutTheModelsOrThePickedTopics() {
        let pt = catalog.tier("encyclopedia")!.packIdsFor("pt").compactMap(catalog.byId)
        let withModels = pt + catalog.models.filter { $0.kind != .corpus }.prefix(2)
        let expected = catalog.byId("wiki-essential-en-5500c-r2")!.sizeBytes + catalog.byId("wiki-core-pt-6000c-r2")!.sizeBytes
        #expect(SetupKnowledge.packsBytes(withModels) == expected)
    }

    @Test func theButtonsTotalIsThePackagesPacksPlusThePickedTopicsEachCountedOnceNoModels() {
        let tier = catalog.tier("encyclopedia")!.packIdsFor("pt").compactMap(catalog.byId)
        let topic = catalog.byId("wiki-arts-pt-topic-r2")!
        let models = Array(catalog.models.filter { $0.kind != .corpus }.prefix(2))
        #expect(SetupKnowledge.packsBytes(tier, topics: [topic, tier[0]]) == SetupKnowledge.packsBytes(tier) + topic.sizeBytes)
        #expect(SetupKnowledge.packsBytes(tier + models, topics: []) == SetupKnowledge.packsBytes(tier))
    }

    @Test func theFineSizeMovesWithASmallPackOverAGigabyte() {
        #expect(Units.formatBytesFine(1_630_000_000) == "1.63 GB")
        #expect(Units.formatBytesFine(1_643_000_000) == "1.64 GB")
        #expect(Units.formatBytesFine(986_000_000) == "986 MB")
        #expect(Units.formatBytesFine(1_630_000_000, locale: Locale(identifier: "pt")) == "1,63 GB")
    }

    @Test func thePortugueseTierReplacesTheEnglishListAndAnUnknownLanguageKeepsIt() {
        let enc = catalog.tier("encyclopedia")!
        #expect(enc.packIdsFor("pt") == ["wiki-essential-en-5500c-r2", "wiki-core-pt-6000c-r2"])
        #expect(enc.packIdsFor("pt") == enc.packIdsFor("pt-BR"))
        #expect(enc.packIdsFor("en") == ["wiki-essential-en-5500c-r2", "wiki-vital5-en-5500c-r2"])
        #expect(enc.packIdsFor("en") == enc.packIdsFor(nil))
        #expect(catalog.tier("full")!.packIdsFor("pt") == ["wiki-essential-en-5500c-r2"])
    }
}
