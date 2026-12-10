import Foundation
import Testing
@testable import BoarModels
@testable import BoarRAG

/// Port of EssentialPackTest.kt (backlog 11 and the granite r2 switch): the JSON article sets leave the catalog; the
/// Essential package is a knowledge pack (wiki-essential-en-5500c-r2); every pack setup downloads is built with the search model,
/// granite-embedding-97m-multilingual-r2, downloaded from BOAR's Hugging Face with its GitHub release as the backup.
struct EssentialPackTests {
    let catalog = try! Catalog.bundled()

    private func packs(_ tier: String) -> [CatalogAsset] { (catalog.tier(tier)?.corpusPackIds ?? []).compactMap(catalog.byId) }

    @Test func aPhoneWithoutRoomForTheEncyclopediaGetsTheEssentialKnowledgePack() throws {
        // Setup's Essential package is the catalog tier "full".
        let essential = packs("full")
        #expect(essential.map(\.id) == ["wiki-essential-en-5500c-r2"])
        let pack = try #require(essential.first)
        #expect(pack.format == "sqlite-pack")
        #expect(pack.filename == "corpus/wiki-essential-en-5500c-r2-2026.12.sqlite")
        // BOAR's Hugging Face first, its GitHub release as the backup (adam, Dec 3).
        #expect(pack.sourceUrl.hasPrefix("https://huggingface.co/datasets/BOAR-App/boar-knowledge-packs/resolve/"))
        #expect(pack.fallbackUrl?.hasPrefix("https://github.com/rferrari/boar-app/releases/download/knowledge-packs/") == true)
        // A small pack: about a thousand full articles, not a second Encyclopedia.
        #expect((1_000_000...60_000_000).contains(pack.sizeBytes))
    }

    @Test func theEncyclopediaIsEssentialPlusTheVitalArticlesPackOrPlusThePortugueseCoreForPortugueseUsers() {
        #expect(packs("encyclopedia").map(\.id) == ["wiki-essential-en-5500c-r2", "wiki-vital5-en-5500c-r2"])
        #expect(catalog.tier("encyclopedia")?.corpusPackIdsByLanguage["pt"] == ["wiki-essential-en-5500c-r2", "wiki-core-pt-6000c-r2"])
    }

    @Test func corpusFullAndCorpusStandardAreNoLongerOfferedOrDownloaded() {
        for id in ["corpus-full", "corpus-standard"] {
            #expect(catalog.byId(id) == nil, "\(id)")
            for t in catalog.tiers { #expect(!t.corpusPackIds.contains(id), "\(t.id) - \(id)") }
        }
        #expect(catalog.corpusCatalog.allSatisfy { $0.format == "sqlite-pack" })
    }

    @Test func everyPackSetupDownloadsIsBuiltWithTheSearchModelSetupInstalls() throws {
        // The app opens a pack only when its embeddingModelSha256 is the search model's; a pack built with another model
        // would download and then be ignored, leaving a small phone with the built-in articles only.
        let search = try #require(catalog.models.first { $0.kind == .embedding && $0.required })
        let raw = try #require(JSONSerialization.jsonObject(with: BoarData.data(.catalog)) as? [String: Any])
        let entries = try #require(raw["models"] as? [[String: Any]])
        let packIds = Set(catalog.tiers.flatMap { $0.corpusPackIds + $0.corpusPackIdsByLanguage.values.flatMap { $0 } })
        #expect(!packIds.isEmpty)
        for id in packIds {
            let entry = try #require(entries.first { $0["id"] as? String == id })
            #expect(entry["embeddingModelSha256"] as? String == search.sha256, "\(id)")
        }
    }

    @Test func theSearchModelIsGraniteR2AndTheRetrieverKnowsItsFloors() throws {
        // A model SearchModelFloors doesn't know would get bge-small's floors, which let r2's unrelated passages
        // (cosine ~0.67) through.
        let search = try #require(catalog.models.first { $0.kind == .embedding && $0.required })
        #expect(search.sha256 == SearchModelFloors.graniteR2Sha256)
        #expect(SearchModelFloors.forModel(search.sha256) == SearchModelFloors.graniteR2)
        #expect(search.filename == "models/embedding.gguf")
        #expect(search.sourceUrl.hasPrefix("https://huggingface.co/BOAR-App/granite-embedding-97m-multilingual-r2-GGUF/"))
        #expect(search.fallbackUrl?.hasPrefix("https://github.com/rferrari/boar-app/releases/download/knowledge-packs/") == true)
        #expect(!catalog.models.contains { $0.sha256 == SearchModelFloors.bgeSmallSha256 })
        // The Encyclopedia's Vital Articles pack is the r2 build, not the bge-small one on knowledge-pack-v1.
        let vital = try #require(catalog.byId("wiki-vital5-en-5500c-r2"))
        #expect(!vital.sourceUrl.contains("/knowledge-pack-v1/"))
    }

    @Test func theAppCarriesTheBuiltInArticlesAndNoOtherArticleSet() throws {
        // Android's APK test: only corpus/corpus.json ships; the Essential package is downloaded.
        let data = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../App/Resources/Data").standardized
        let files = try FileManager.default.contentsOfDirectory(atPath: data.path(percentEncoded: false))
        #expect(files.contains("corpus.json"))
        #expect(!files.contains { $0.hasPrefix("corpus-standard") || $0.hasPrefix("corpus-full") })
    }
}
