import Foundation
import Testing

/// Android's DeviceSetupTest (2.1.0, BOAR-81): Evaluation gains a folded Device Setup, where the builders' rows from
/// Settings went. iOS reads its SwiftUI sources as Android's test reads its Compose sources.
struct DeviceSetupWiringTests {
    private func setup() throws -> String { try AppSource.text("App/Features/Evaluation/DeviceSetup.swift") }

    /// One group: from its `Section {` to its header's title.
    private func group(_ title: String) throws -> String {
        let s = try setup()
        let after = try #require(s.range(of: "Text(\"\(title)\")"), Comment(rawValue: title)).lowerBound
        let start = try #require(s.range(of: "Section {", options: .backwards, range: s.startIndex..<after)).lowerBound
        return String(s[start..<after])
    }

    @Test func fourGroupsEngineAnsweringMemoryDiagnosticsEachWithItsRows() throws {
        // The engine's rows themselves, in this group (BOAR-97, CodeRabbit): on iOS the Engine Tweaks page.
        let engine = try group("Engine")
        for k in ["DrillDownPicker(title: \"Engine\"", "EngineTweaksScreen(services: services, bridge: bridge)"] { #expect(engine.contains(k), "engine \(k)") }
        let answering = try group("Answering")
        for k in ["SettingsLabel(\"Answer Length\"", "SettingsLabel(\"Adaptive Routing\"", "SettingsLabel(\"Staged Quotes\"", "historyTurnThreshold"] {
            #expect(answering.contains(k), "answering \(k)")
        }
        let memory = try group("Memory")
        for k in ["SettingsLabel(\"Free Memory When I Leave BOAR\"", "SettingsLabel(\"Free Memory After\""] { #expect(memory.contains(k), "memory \(k)") }
        let diagnostics = try group("Diagnostics")
        for k in ["SettingsLabel(\"Show Technical Details\"", "DeviceInfoScreen(services: services)"] { #expect(diagnostics.contains(k), "diagnostics \(k)") }
        // The engine tweaks still apply to the chat on its next answer; the debug log stays on that page.
        let tweaks = try AppSource.text("App/Features/Settings/EngineTweaksScreen.swift")
        #expect(tweaks.contains("services.reloadForTweaks()") && tweaks.contains("DebugLogSection(bridge: bridge)"))
    }

    /// SettingsDeclutterTest (2.1.0): free memory, staged quotes and technical details are in Device Setup, once each, and
    /// no longer in Settings.
    @Test func theRowsAreInDeviceSetupOnceEachAndSettingsHasNone() throws {
        let s = try setup()
        for w in ["$0.freeMemoryInBackground = $1", "$0.freeMemoryAfterMinutes = $1", "$0.stagedQuotes = $1", "$0.showLiveStats = $1"] {
            #expect(s.components(separatedBy: w).count == 2, "\(w)")
        }
        for f in try AppSource.swiftFiles(under: "App/Features/Settings") {
            let text = try AppSource.text(f)
            #expect(!text.contains("freeMemoryInBackground = $1") && !text.contains("AdvancedSettingsScreen"), "\(f)")
        }
        #expect(!FileManager.default.fileExists(atPath: Fixtures.root.appending(path: "App/Features/Settings/AdvancedSettingsScreen.swift").path))
    }

    @Test func itsWordsAreInEnglishAndPortuguese() throws {
        for (k, pt) in [("Device Setup", "Ajustes do aparelho"), ("Engine", "Motor"), ("Answering", "Respostas"), ("Memory", "Memória"),
                        ("Diagnostics", "Diagnóstico"),
                        ("How BOAR runs on this %@. The engine settings apply to the chat from its next answer.",
                         "Como o BOAR roda neste %@. Os ajustes do motor valem para a conversa a partir da próxima resposta.")] {
            #expect(try AppSource.portuguese(k) == pt, "\(k)")
        }
    }
}

/// Android's EvaluationCardTest (2.1.0, BOAR-81): Evaluation is reached from the Model Catalog, a card under the models;
/// back returns there.
struct EvaluationCardWiringTests {
    @Test func theCatalogHasTheCardOnlyWithAnEvaluationToOpen() throws {
        let models = try AppSource.text("App/Features/Models/ModelsScreen.swift")
        let card = try #require(models.range(of: "if let evaluation = model.evaluation {"))
        let storage = try #require(models.range(of: "Section(\"Storage\")"))
        #expect(card.lowerBound < storage.lowerBound)
        // A push on iOS, so Back returns to Models; the Mac's main window selects the screen.
        #expect(models.contains("NavigationLink {\n                    EvaluationScreen(controller: evaluation, chatBusy: model.chat?.isAnswering ?? false)"))
        #expect(models.contains("Button { model.selection = .screen(.evaluation) } label: { EvaluationCard() }"))
        let body = try AppSource.slice(models, after: "struct EvaluationCard: View {", before: "\n}\n")
        #expect(body.contains("Text(\"Models Evaluation\")") && body.contains("Text(\"Test models on this \\(Platform.deviceNoun) and find the setup that fits it.\")"))
        #expect(try AppSource.portuguese("Models Evaluation") == "Avaliação de Modelos")
        #expect(try AppSource.portuguese("Test models on this %@ and find the setup that fits it.") == "Teste modelos neste %@ e encontre o ajuste que serve para ele.")
    }

    /// Android's native_rule_TWEAKS and the Mac's address: no text the user reads names Settings › Advanced any more.
    @Test func noUserTextNamesSettingsAdvanced() throws {
        let old = try Regex("Settings (›|→|>) Advanced|Ajustes → Avançado|Configurações › Avançado")
        let catalog = try #require(JSONSerialization.jsonObject(with: Data(AppSource.text("App/Resources/Localizable.xcstrings").utf8)) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: Any])
        #expect(strings.keys.filter { $0.contains(old) }.isEmpty)
        for f in try AppSource.swiftFiles(under: "App") { #expect(try !AppSource.text(f).contains(old), "\(f)") }
        #expect(try AppSource.portuguese("Tinker with the engine in Models › Models Evaluation › Device Setup.")
            == "Mexa no motor em Modelos › Avaliação de Modelos › Ajustes do aparelho.")
    }
}
