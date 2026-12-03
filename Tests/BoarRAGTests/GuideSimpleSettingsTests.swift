import BoarCore
@testable import BoarRAG
import Foundation
import Testing

/// Android GuideSimpleSettingsTest (2.1.0, BOAR-81): the guide BOAR answers about itself from has no profiles, and says where
/// the advanced settings went. The text is Android's (the guide is shared); Android's docs/USING.md case has no iOS file.
@Suite struct GuideSimpleSettingsTests {
    private static func asset(_ name: String) throws -> String {
        try String(contentsOf: Fixtures.root.appending(path: "App/Resources/Data/\(name)"), encoding: .utf8)
    }

    private let en: String
    private let pt: String

    init() throws {
        en = try Self.asset("boar-guide-en.md")
        pt = try Self.asset("boar-guide-pt.md")
    }

    private func section(_ md: String, _ title: String) -> String {
        let after = md.components(separatedBy: "## \(title)\n").dropFirst().first ?? ""
        return after.components(separatedBy: "\n## ").first ?? ""
    }

    @Test func noProfilesSectionAndNoProfileTweaksOrExperimentalAnywhere() {
        for w in ["## Profiles", "Starter", "Explorer", "In Pro", "Advanced tweaks", "Experimental", "Settings → How BOAR answers"] {
            #expect(!en.contains(w), "en: \(w)")
        }
        #expect(en.range(of: "profile", options: .caseInsensitive) == nil)
        for w in ["## Perfis", "Iniciante", "Explorador", "No Pro", "Ajustes avançados", "Experimental", "Configurações → Como o BOAR responde"] {
            #expect(!pt.contains(w), "pt: \(w)")
        }
        #expect(pt.range(of: "perfil", options: .caseInsensitive) == nil)
    }

    @Test func theAdvancedSettingsAreInEvaluationFromTheModelCatalog() {
        let e = section(en, "Evaluation and device setup")
        #expect(e.contains("advanced settings") && e.contains("Model Catalog") && e.contains("Models Evaluation") && e.contains("Device setup"))
        for row in ["presets", "Max output tokens", "Adaptive routing", "Staged quotes", "Free memory when I leave BOAR", "Show technical details",
                    "Debug log", "Reset to Auto"] {
            #expect(e.contains(row), "en: \(row)")
        }
        let p = section(pt, "Avaliação e ajustes do aparelho")
        #expect(p.contains("configurações avançadas") && p.contains("Catálogo de Modelos") && p.contains("Avaliação de Modelos") && p.contains("Ajustes do aparelho"))
        for row in ["predefinições", "Máximo de tokens de saída", "Roteamento adaptativo", "Citações em etapas", "Liberar memória quando eu sair do BOAR",
                    "Mostrar detalhes técnicos", "Log de depuração", "Voltar ao Automático"] {
            #expect(p.contains(row), "pt: \(row)")
        }
    }

    @Test func settingsListsItsSectionsAsTheAppShowsThem() {
        let s = section(en, "Settings")
        for w in ["one page for everyone", "Display & theme", "Language and voice", "Chats", "PIN lock", "Plugins", "Start over", "About BOAR", "style button"] {
            #expect(s.contains(w), "en: \(w)")
        }
        let p = section(pt, "Configurações")
        for w in ["uma página para todos", "Exibição e tema", "Idioma e voz", "Conversas", "Bloqueio por PIN", "Plugins", "Recomeçar", "Sobre o BOAR", "botão de estilo"] {
            #expect(p.contains(w), "pt: \(w)")
        }
    }

    @Test func askingWhereTheAdvancedSettingsAreSearchesTheGuideENAndPT() {
        for q in ["Where are the advanced settings?", "where are advanced settings", "Onde ficam as configurações avançadas?",
                  "onde estão as configuracoes avancadas", "What is Device setup?", "o que são os ajustes do aparelho?"] {
            #expect(BoarPack.aboutBoar(q), "\(q)")
        }
        // Generic words alone still don't.
        for q in ["what are the settings of a sonata?", "advanced mathematics books"] { #expect(!BoarPack.aboutBoar(q), "\(q)") }
    }
}
