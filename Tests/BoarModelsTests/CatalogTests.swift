import Foundation
import Testing
@testable import BoarModels

/// Reads the real exported catalog (scripts/export-native-data.mjs), bundled in BoarModels, so a mismatch with manifest.ts fails here.
@Suite struct CatalogTests {
    let catalog = try! Catalog.bundled()

    @Test func answerModelsAreTheDefaultThenTheCompactTier() {
        #expect(catalog.defaultAnswerModel.id == "qwen3-4b-instruct-2507-q4km")
        #expect(catalog.compactAnswerModel.id == "qwen3-1.7b-q4km")
        // Two compact models since Dec 8: Qwen3 1.7B, and LFM3-1.7B-BR for Portuguese (PortugueseModelTests).
        #expect(catalog.answerModels.map(\.id) == ["qwen3-4b-instruct-2507-q4km", "qwen3-1.7b-q4km", "lfm3-1.7b-br-q4km"])
    }

    @Test func setupOffersEverySuggestedModelSmallestFirstNeverAHiddenOne() {
        let ids = catalog.setupModels.map(\.id)
        #expect(ids.first == "qwen2.5-1.5b-instruct-q4km")
        #expect(catalog.answerModels.allSatisfy { ids.contains($0.id) })
        #expect(!ids.contains("phi-3.5-mini-instruct-q4km"))
        #expect(catalog.setupModels.map(\.sizeBytes) == catalog.setupModels.map(\.sizeBytes).sorted())
    }

    @Test func requiredModelsAreTheEmbeddingModelPlusTheDefaultAnswerModel() {
        #expect(Set(catalog.requiredModels.map(\.kind)) == [.embedding, .llm])
    }

    @Test func everyAssetHasAPinnedSha256AndAFileUnderTheAppsFolder() {
        for it in catalog.models {
            #expect(it.sha256.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil, "\(it.id)")
            #expect(!it.filename.trimmingCharacters(in: .whitespaces).isEmpty && !it.filename.hasPrefix("/"), "\(it.id)")
        }
    }

    @Test func everyTierPointsAtCorpusAssetsThatExist() {
        let corpus = Set(catalog.corpusCatalog.map(\.id))
        for t in catalog.tiers { for p in t.corpusPackIds { #expect(corpus.contains(p), "\(t.id): \(p)") } }
    }

    @Test func architectureIsOptionalSoOlderCatalogsAndSavedModelsStillParse() throws {
        #expect(catalog.models.allSatisfy { $0.architecture == nil })
        let asset = #"{"id":"hf-a-b","kind":"llm","label":"b","filename":"models/hf-a-b.gguf","sizeBytes":1,"sha256":"","sourceUrl":"u","license":"l","description":"d","required":false}"#
        #expect(try JSONDecoder().decode(CatalogAsset.self, from: Data(asset.utf8)).architecture == nil)
        let withArch = String(asset.dropLast()) + #","architecture":"lfm2moe"}"#
        #expect(try JSONDecoder().decode(CatalogAsset.self, from: Data(withArch.utf8)).architecture == "lfm2moe")
    }

    @Test func phi35MiniIsNoLongerSuggestedAndNothingSetupNeedsIsHidden() {
        #expect(catalog.models.filter(\.hidden).map(\.id) == ["phi-3.5-mini-instruct-q4km"])
        for m in catalog.requiredModels + catalog.answerModels { #expect(!m.hidden, "\(m.id)") }
    }

    @Test func ling3_0TinyIsInTheCatalogFor12GBPhonesPinnedAndNeverTheRecommendedModel() throws {
        let id = "hf-bartowski-ling-3-0-tiny-gguf-ling-3-0-tiny-q4-0-gguf"
        let ling = try #require(catalog.models.first { $0.id == id })
        #expect(ling.kind == .llm)
        #expect(ling.sizeBytes == 4_623_917_248)
        #expect(ling.sha256 == "c1a548fd60cfb5a46d6e5fd7635224dec473664c9320a656132106bf7ce23cfb")
        #expect(ling.sourceUrl == "https://huggingface.co/bartowski/Ling-3.0-tiny-GGUF/resolve/ea072726af0d2e8ba325b2f90fc0efa762105a91/Ling-3.0-tiny-Q4_0.gguf")
        // The same file name Discover gives it, so a phone that added it by hand lists it once.
        #expect(ling.filename == "models/\(id).gguf")
        #expect(ling.license == "MIT")
        #expect(ling.description.contains("inclusionAI") && ling.description.contains("bartowski"))
        #expect(!ling.hidden && !ling.required && ling.answerTier == nil && ling.pick == nil)
        #expect(catalog.setupModels.map(\.id).contains(id))
        // The 12 GB recommendation and badges stay as they were.
        let gb = Int64(1024 * 1024 * 1024)
        #expect(SetupModel.recommended(catalog.setupModels, totalRamBytes: 10 * gb + gb * 7 / 10)?.id == "qwen3-4b-instruct-2507-q4km")
        #expect(SetupModel.recommended(catalog.setupModels, totalRamBytes: 7 * gb)?.id == "qwen3-1.7b-q4km")
        #expect(catalog.models.filter { SetupModel.picked($0, totalRamBytes: 11 * gb) }.map(\.id) == ["lfm2.5-8b-a1b-q4km"])
        // Measured on the X6 (12 GB): no "may be slow" there; still flagged on an 8 GB phone.
        #expect(!SetupModel.heavyForPhone(ling, totalRamBytes: 10 * gb + gb * 7 / 10))
        #expect(SetupModel.heavyForPhone(ling, totalRamBytes: 7 * gb))
    }

    /// android fb67fdfa: Llama 3.2 3B Instruct (Q4_K_M), pinned, under Meta's license, never recommended.
    @Test func llama3_2_3BIsInTheCatalogPinnedAndNeverTheRecommendedModel() throws {
        let id = "hf-bartowski-llama-3-2-3b-instruct-gguf-llama-3-2-3b-instruct-q4-k-m-gguf"
        let llama = try #require(catalog.models.first { $0.id == id })
        #expect(llama.kind == .llm && llama.shortName == "Llama 3.2 3B")
        #expect(llama.sizeBytes == 2_019_377_696)
        #expect(llama.sha256 == "6c1a2b41161032677be168d354123594c0e6e67d2b9227c84f296ad037c728ff")
        #expect(llama.license == "Llama 3.2 Community License")
        #expect(llama.description.contains("Built with Llama"))
        #expect(llama.filename == "models/\(id).gguf")
        #expect(!llama.hidden && !llama.required && llama.answerTier == nil && llama.pick == nil && llama.fineFromRamGiB == nil)
        #expect(catalog.setupModels.map(\.id).contains(id))
        #expect(catalog.answerModels.map(\.id).contains(id) == false)
    }

    @Test func parsesCuratedCapabilitiesAndDefaults() throws {
        let four = catalog.defaultAnswerModel
        #expect(four.capabilities?.usesChatTemplate == true)
        #expect(four.capabilities?.roles == ["general", "fast"])
        #expect(four.shortName == "Qwen3 4B")
        let lfm = try #require(catalog.byId("lfm2.5-8b-a1b-q4km"))
        #expect(lfm.capabilities == nil && !lfm.hidden && !lfm.bundled && lfm.requires.isEmpty)
        #expect(catalog.tier("full")?.corpusPackIds == ["wiki-essential-en-5500c-r2"])
        #expect(catalog.storageBudgetBytes == 50_000_000_000)
    }

    @Test func ignoresUnknownKeysAndRejectsUnknownKinds() throws {
        let ok = #"{"storageBudgetBytes":1,"ramBudgetBytes":2,"extra":true,"tiers":[],"models":[{"id":"a","kind":"corpus","label":"A","filename":"corpus/a","sizeBytes":3,"sha256":"","sourceUrl":"","license":"x","description":"","required":false,"future":1}]}"#
        #expect(try Catalog.parse(ok).models.first?.kind == .corpus)
        #expect(throws: (any Error).self) { try Catalog.parse(ok.replacingOccurrences(of: "\"corpus\"", with: "\"video\"")) }
    }

    @Test func allBundledDataFilesAreValidJSON() throws {
        for f in BoarData.File.allCases {
            let obj = try JSONSerialization.jsonObject(with: BoarData.data(f))
            #expect(obj is [String: Any] || obj is [Any], "\(f)")
        }
    }
}
