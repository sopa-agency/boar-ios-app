import BoarModels
import Foundation
import Testing

/// adam, Dec 8: 2.2 comes out with the Brazilian Portuguese model and the Portuguese packs. LFM3-1.7B-BR (Fabricio Carraro's
/// fine-tune of LFM3-1.7B) is setup's pick for a Portuguese user on every phone: 0.477 against Qwen3 1.7B's 0.472 and Qwen3 4B's
/// 0.496 with the PT core pack (Dec 4, Opus judge, 29 questions). Port of PortugueseModelTest.kt; it needs a llama.cpp that
/// knows the `lfm3` architecture (Android's bump of Dec 8; ours is still b11010).
@Suite struct PortugueseModelTests {
    private let catalog = try! Catalog.bundled()
    private let gib = 1024.0 * 1024 * 1024
    private func ram(_ g: Double) -> Int64 { Int64(g * gib) }
    private let id = "lfm3-1.7b-br-q4km"
    private var lfm3: CatalogAsset { catalog.byId(id)! }

    @Test func lfm3IsInTheCatalogPinnedToBartowskisQ4KMPortugueseAndCompact() {
        let m = lfm3
        #expect(m.kind == .llm)
        #expect(m.language == "pt")
        #expect(m.answerTier == .compact)
        #expect(m.sizeBytes == 1_115_637_248)
        #expect(m.sha256 == "2e86af586d6b5a93eb243bcab697db062d586084c08d9cff2181eeef51b5f9a6")
        #expect(m.sourceUrl == "https://huggingface.co/bartowski/fabriciocarraro_LFM3-1.7B-BR-GGUF/resolve/e2a494a9adc4e91c90327f7004e8946dc8e0ed2c/fabriciocarraro_LFM3-1.7B-BR-Q4_K_M.gguf")
        #expect(m.license == "LFM Open License v1.0")
    }

    @Test func portugueseSetupRecommendsLFM3BROn8GBAnd12GBPhones() {
        for r in [7.3, 10.7, 3.8] { #expect(SetupModel.recommended(catalog.setupModels, totalRamBytes: ram(r), language: "pt")?.id == id, "ram \(r)") }
        #expect(SetupModel.recommended(catalog.setupModels, totalRamBytes: ram(7.3), language: "pt-BR")?.id == id)
    }

    @Test func englishSetupKeepsQwen3ByRAM() {
        #expect(SetupModel.recommended(catalog.setupModels, totalRamBytes: ram(7.3), language: "en")?.id == "qwen3-1.7b-q4km")
        #expect(SetupModel.recommended(catalog.setupModels, totalRamBytes: ram(10.7), language: "en")?.id == "qwen3-4b-instruct-2507-q4km")
        #expect(SetupModel.recommended(catalog.setupModels, totalRamBytes: ram(7.3))?.id == "qwen3-1.7b-q4km")
        // The compact tier's own model stays Qwen3 1.7B.
        #expect(catalog.compactAnswerModel.id == "qwen3-1.7b-q4km")
    }

    @Test func lfm3BRIsNeverHeavyOrTooBigAsACompactModel() {
        #expect(!SetupModel.heavyForPhone(lfm3, totalRamBytes: ram(7.3)))
        #expect(!SetupModel.tooBigForPhone(lfm3, totalRamBytes: ram(3.8)))
        #expect(SetupModel.forSetup(catalog.setupModels, totalRamBytes: ram(7.3), present: []).contains(lfm3))
    }

    /// Android reads its Kotlin; the Swift counterpart reads SetupFlow's source (SetupViewModel's role here).
    @Test func setupRecommendsBySetupLanguageAndFollowsALanguageChangeUntilTheUserPicks() throws {
        let flow = try AppSource.text("App/Sources/Model/SetupFlow.swift")
        #expect(flow.contains("SetupModel.recommended(services.catalog.setupModels, totalRamBytes: totalRamBytes, language: Self.language(services))"))
        let refresh = try AppSource.slice(flow, after: "private func updatePlans()", before: "let packages =")
        #expect(refresh.contains("SetupModel.recommended(services.catalog.setupModels, totalRamBytes: totalRamBytes, language: setupLanguage)"))
        #expect(refresh.contains("if !answerChosen { chosenId = rec }"))
    }

    @Test func theKnowledgePagesLanguageFilterStartsOnTheAppsLanguage() throws {
        #expect(PackLanguage.defaultFor("pt") == .pt)
        #expect(PackLanguage.defaultFor("pt-BR") == .pt)
        #expect(PackLanguage.defaultFor("en") == .en)
        #expect(PackLanguage.defaultFor("de") == .en)
        #expect(PackLanguage.defaultFor(nil) == .en)
        let controller = try AppSource.text("App/Features/Models/ModelsController.swift")
        #expect(controller.contains("packLanguage = PackLanguage.defaultFor("))
        #expect(!controller.contains("var packLanguage: PackLanguage.Filter = .all"))
    }

    @Test func setupsStartRefreshesTheRecommendationAndTheNoteFollowsMemoryNotLanguage() throws {
        let flow = try AppSource.text("App/Sources/Model/SetupFlow.swift")
        #expect(try AppSource.slice(flow, after: "func next() {", before: "/// Step 2's Continue").contains("refreshPlans()"))
        #expect(try AppSource.text("App/Features/Setup/ModelStep.swift").contains("SetupModel.compactForMemory(rec)"))
    }
}
