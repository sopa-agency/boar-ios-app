import BoarCore
import Foundation
import Testing

/// Android SimpleSettingsTest, NoProfilesTest and RowHomesTest (2.1.0, BOAR-81), plus what the Settings screens must keep,
/// read from the app's Swift source (the app target has no unit-test host; see `AppSource`).
struct SettingsWiringTests {
    private func catalogValues() throws -> [String: String] {
        let catalog = try #require(JSONSerialization.jsonObject(with: Data(AppSource.text("App/Resources/Localizable.xcstrings").utf8)) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: Any])
        var pt: [String: String] = [:]
        for (key, entry) in strings {
            let unit = (((entry as? [String: Any])?["localizations"] as? [String: Any])?["pt"] as? [String: Any])?["stringUnit"] as? [String: Any]
            if let value = unit?["value"] as? String { pt[key] = value }
        }
        return pt
    }

    private var page: String { get throws { try AppSource.slice(try AppSource.text("App/Features/Settings/SettingsScreen.swift"),
                                                                 after: "struct SettingsScreen: View {", before: "\n}\n") } }

    // MARK: SimpleSettingsTest

    /// No profiles, no answer styles, no Experimental: the chat's style button has the styles and Deep Research.
    @Test func noProfilesNoAnswerStylesNoExperimental() throws {
        let settings = try AppSource.text("App/Features/Settings/SettingsScreen.swift")
        for gone in ["UserProfile", "SettingsPart", "ProfilePills", "ProfileCopy", "SettingsToneSection", "SettingsExperimentalSection",
                     "SettingsMovedRows", "userProfile", "profileNotePending"] {
            #expect(!settings.contains(gone), "\(gone)")
        }
        let fm = FileManager.default
        for f in ["SettingsToneSection", "SettingsExperimentalSection", "ProfilePills"] {
            #expect(!fm.fileExists(atPath: Fixtures.root.appending(path: "App/Features/Settings/\(f).swift").path), "\(f)")
        }
        let tone = try AppSource.text("App/Features/Chat/ToneSheet.swift")
        #expect(tone.contains("ForEach(chat.tones, id: \\.id)") && tone.contains("$chat.deepResearchEnabled"))
    }

    /// The sections in Android's order: Display, Language and voice, Chats, Privacy, Plugins, Start Over, About (the custom
    /// setup line first; no Answers section since Dec 6: Read more sources is in Chats). No Advanced: its rows are in Evaluation › Device Setup.
    @Test func sectionsInOrder() throws {
        let p = try page
        let order = ["SettingsCustomSetupLine(", "SettingsDisplaySection(", "SettingsVoiceSection(",
                     "SettingsMemorySection(", "SettingsSecuritySection(", "if LabsBuild.experimental { SettingsPluginsSection() }",
                     "SettingsRecoverySection(", "AboutScreen()"]
        var at = p.startIndex
        for o in order {
            let r = try #require(p.range(of: o, range: at..<p.endIndex), Comment(rawValue: o))
            at = r.upperBound
        }
        #expect(!p.contains("SettingsLibrarySection") && !p.contains("SettingsAnswersSection"))
        #expect(!p.contains("Advanced"))
        #expect(p.components(separatedBy: "AboutScreen()").count == 2, "About is the last row, once")
        // The embedding warning is the Models list's.
        #expect(try AppSource.text("App/Features/Models/ModelsScreen.swift").contains("missingSearchModel"))
    }

    /// Display has the Boarverse switch; Chats keeps the chats' rows (recent turns moved to Advanced).
    @Test func displayHasBoarverseAndChatsKeepsTheChatsRows() throws {
        let display = try AppSource.text("App/Features/Settings/SettingsDisplaySection.swift")
        #expect(display.contains("SettingsLabel(\"Boarverse\", symbol: Symbols.avatars)"))
        let chats = try AppSource.text("App/Features/Settings/SettingsMemorySection.swift")
        for k in ["Summarize Older Turns", "Generate Chat Titles", "Chats to Keep", "SettingsClearChatsRows(services: services)"] {
            #expect(chats.contains(k), "\(k)")
        }
        #expect(!chats.contains("historyTurnThreshold"))
        #expect(try catalogValues()["Chats"] == "Conversas")
    }

    /// Plugins: the line, the Plugins switch with its storage limit, the list; only in a build with plugins.
    @Test func pluginsSection() throws {
        let settings = try AppSource.text("App/Features/Settings/SettingsScreen.swift")
        let plugins = try AppSource.slice(settings, after: "struct SettingsPluginsSection: View {", before: "\n}\n")
        #expect(plugins.contains("SettingsLabel(\"Plugins\", symbol: Symbols.labs)"))
        #expect(plugins.contains("Labs.storageLimitChoices"))
        #expect(plugins.contains("model.selection = .screen(.labs)"))
        #expect(plugins.contains("Text(\"Extra tools in the menu and under answers. Each one can be switched on or off.\")"))
        #expect(try page.contains("if LabsBuild.experimental { SettingsPluginsSection() }"))
        #expect(try catalogValues()["Plugins"] == "Plugins")
    }

    /// A chat setup that isn't Auto shows one line, with Reset to Auto, through the services (leaving Settings doesn't cancel it).
    @Test func aCustomChatSetupShowsOneLineWithResetToAuto() throws {
        let settings = try AppSource.text("App/Features/Settings/SettingsScreen.swift")
        let custom = try AppSource.slice(settings, after: "struct SettingsCustomSetupLine: View {", before: "\n}\n")
        #expect(custom.contains("if !bridge.read({ $0.engineTweaks.isAuto }) {"))
        #expect(custom.contains("services.settings.engineTweaks = EngineTweaks()") && custom.contains("services.reloadForTweaks()"))
        #expect(!custom.contains("Task {"))
        let pt = try catalogValues()
        #expect(pt["Chat setup: custom, from Evaluation"] == "Ajuste da conversa: personalizado, da Avaliação")
        #expect(pt["Reset to Auto"] == "Voltar ao Automático")
        #expect(try AppSource.text("App/Features/Settings/MacSettingsView.swift").contains("SettingsCustomSetupLine(services: services, bridge: bridge)"))
    }

    // MARK: the row pattern (android f5cc85bd)

    /// Label left, control right: Start Over's three rows, Chat history and the speech engine each have a note and a button
    /// or a status on the right; the deleting ones in the danger color.
    @Test func rowsHaveTheLabelLeftAndTheControlRight() throws {
        let recovery = try AppSource.text("App/Features/Settings/SettingsRecoverySection.swift")
        let rows = ["SettingsActionRow(\"Onboarding\"", "SettingsRowButton(\"Launch\"", "SettingsActionRow(\"Reset Settings\"",
                    "SettingsRowButton(\"Reset\")", "SettingsActionRow(\"Delete All Data\"", "SettingsRowButton(\"Delete\", danger: true)"]
        var at = recovery.startIndex
        for r in rows {
            let found = try #require(recovery.range(of: r, range: at..<recovery.endIndex), Comment(rawValue: r))
            at = found.upperBound
        }
        let clear = try AppSource.text("App/Features/Settings/SettingsClearChatsRows.swift")
        #expect(clear.contains("SettingsActionRow(\"Chat History\"") && clear.contains("SettingsRowButton(\"Delete\", danger: !cleared)"))
        #expect(try AppSource.text("App/Features/Settings/SettingsVoiceSection.swift").contains("SettingsActionRow(\"Speech-to-Text Engine\""))
        let pt = try catalogValues()
        #expect(pt["Onboarding"] == "Configuração inicial" && pt["Launch"] == "Abrir" && pt["Reset"] == "Redefinir")
        #expect(pt["Delete All Data"] == "Apagar todos os dados" && pt["Delete"] == "Apagar")
        #expect(pt["Chat History"] == "Histórico de conversas" && pt["Chats to Keep"] == "Conversas a manter")
        #expect(pt["Deletes every saved chat. Asks first."] == "Apaga todas as conversas salvas. Pergunta antes.")
        #expect(pt["Models, search indexes and chats. The app starts over."] == "Modelos, índices de busca e conversas. O app recomeça do zero.")
        #expect(pt["On Device"] == "No aparelho")
    }

    /// The presets' names (android e1e4c09a): Fastest, Balanced (Auto), Battery Saver, Cool Down.
    @Test func presetNames() throws {
        let tweaks = try AppSource.text("App/Features/Settings/EngineTweaksScreen.swift")
        let names = try AppSource.slice(tweaks, after: "static func presetName(", before: "\n    }\n")
        for n in ["\"Fastest\"", "\"Balanced (Auto)\"", "\"Battery Saver\"", "\"Cool Down\""] { #expect(names.contains(n), "\(n)") }
        let pt = try catalogValues()
        #expect(pt["Fastest"] == "Mais rápido" && pt["Balanced (Auto)"] == "Equilibrado (Auto)")
        #expect(pt["Battery Saver"] == "Economia de bateria" && pt["Cool Down"] == "Esfriar")
    }

    // MARK: NoProfilesTest

    @Test func noUserProfileSettingsPartSettleProfileOrLabsProfileHookAnywhere() throws {
        #expect(!FileManager.default.fileExists(atPath: Fixtures.root.appending(path: "Sources/BoarCore/UserProfile.swift").path))
        let files = ["Sources/BoarCore/AppSettings.swift", "Sources/BoarCore/LabDefaults.swift", "App/Sources/Model/AppModel.swift",
                     "App/Sources/Model/SetupFlow.swift", "App/Features/Labs/Labs.swift", "App/Features/Settings/SettingsScreen.swift",
                     "App/Features/Settings/MacSettingsView.swift", "App/Sources/Debug/DebugLaunch.swift"]
        for f in files {
            // The migration names the old note's key once, to delete it.
            let text = try AppSource.text(f).replacingOccurrences(of: "\"profileNotePending\"]", with: "")
            for w in ["UserProfile", "SettingsPart", "settleProfile", "profileNotePending", "profileSettled", "managementShown",
                      "turnedOnByUpdate: [any", "uiProfile"] {
                #expect(!text.contains(w), "\(f) \(w)")
            }
        }
    }

    /// Setup is as a fresh install sees it: no Plugins page.
    @Test func setupHasNoPluginsPage() throws {
        let setup = try AppSource.text("App/Sources/Model/SetupFlow.swift")
        #expect(setup.contains("SetupGuide.pages(experimental: false, pinSetBefore: lockOn, notifications: false)"))
    }

    // MARK: RowHomesTest

    /// Every row Settings had is in its new home: the chat's style sheet, or Evaluation › Device Setup's groups (2.1.0).
    @Test func everyRowSettingsHadIsInItsNewHome() throws {
        let advanced = try AppSource.text("App/Features/Evaluation/DeviceSetup.swift")
        func group(_ title: String) throws -> String {
            let after = try #require(advanced.range(of: "Text(\"\(title)\")"), Comment(rawValue: title)).lowerBound
            let start = try #require(advanced.range(of: "Section {", options: .backwards, range: advanced.startIndex..<after)).lowerBound
            return String(advanced[start..<after])
        }
        let tone = try AppSource.text("App/Features/Chat/ToneSheet.swift")
        let display = try AppSource.text("App/Features/Settings/SettingsDisplaySection.swift")
        let plugins = try AppSource.slice(try AppSource.text("App/Features/Settings/SettingsScreen.swift"), after: "struct SettingsPluginsSection", before: "\n}\n")
        let table: [(String, String, String)] = [
            ("Styles", tone, "ForEach(chat.tones, id: \\.id)"),
            ("Deep Research", tone, "$chat.deepResearchEnabled"),
            ("Engine choice", try group("Engine"), "DrillDownPicker(title: \"Engine\""),
            ("Engine tweaks", try group("Engine"), "EngineTweaksScreen(services: services, bridge: bridge)"),
            ("Evaluation link: catalog card", try AppSource.text("App/Features/Models/ModelsScreen.swift"), "EvaluationCard()"),
            ("Answer length", try group("Answering"), "SettingsLabel(\"Answer Length\""),
            ("Adaptive routing", try group("Answering"), "SettingsLabel(\"Adaptive Routing\""),
            ("Staged quotes", try group("Answering"), "SettingsLabel(\"Staged Quotes\""),
            ("Turns before summarising", try group("Answering"), "historyTurnThreshold"),
            ("Free memory in background", try group("Memory"), "SettingsLabel(\"Free Memory When I Leave BOAR\""),
            ("Free memory after", try group("Memory"), "SettingsLabel(\"Free Memory After\""),
            ("Show technical details", try group("Diagnostics"), "SettingsLabel(\"Show Technical Details\""),
            ("Device and storage", try group("Diagnostics"), "DeviceInfoScreen(services: services)"),
            ("Boarverse switch", display, "SettingsLabel(\"Boarverse\""),
            ("Plugins switch and storage limit", plugins, "Labs.storageLimitChoices"),
            ("Plugins list link", plugins, "Text(\"Open Plugins\")"),
        ]
        for (row, home, proof) in table { #expect(home.contains(proof), "\(row)") }
        #expect(try AppSource.text("App/Features/Settings/EngineTweaksScreen.swift").contains("DebugLogSection(bridge: bridge)"))
        let pt = try catalogValues()
        #expect(pt["Answering"] == "Respostas" && pt["Memory"] == "Memória" && pt["Diagnostics"] == "Diagnóstico")
    }

    /// No Portuguese string translates the name Boar (the animal, "um javali", is the one allowed), and the avatars keep it.
    @Test func boarKeepsItsNameInPortuguese() throws {
        let pt = try catalogValues()
        for (key, value) in pt where key != "a wild boar" {
            #expect(value.range(of: #"\bjavali"#, options: [.regularExpression, .caseInsensitive]) == nil, "\(key): \(value)")
        }
        #expect(pt["Cosmo Boar"] == "Boar Cósmico")
    }

    /// Display & theme holds the Boar Avatar strip with an "All ›" box and no count; there is no section of its own.
    @Test func avatarsLiveInDisplay() throws {
        let d = try AppSource.text("App/Features/Settings/SettingsDisplaySection.swift")
        #expect(d.contains("AvatarStrip.pick("))
        #expect(d.contains("Text(\"Boar Avatar\")") && d.contains("Text(\"All ›\")"))
        #expect(d.contains("if let vault, vault.enabled {\n                AvatarPicker(vault: vault)"))
        // Ten avatars and All in a row that scrolls sideways (2fd000e0).
        let picker = try AppSource.slice(d, after: "private struct AvatarPicker: View {", before: "\n}\n")
        #expect(picker.contains("ScrollView(.horizontal, showsIndicators: false) {\n                HStack(spacing: 8) {"))
        let fm = FileManager.default
        #expect(!fm.fileExists(atPath: Fixtures.root.appending(path: "App/Features/Settings/SettingsAvatarsSection.swift").path))
        let pt = try catalogValues()
        #expect(pt["Boar Avatar"] == "Avatar do Boar" && pt["All ›"] == "Todos ›")
    }

    /// The tour is gone: no screen, no strings, and Start Over has no "See the tour".
    @Test func tourIsGone() throws {
        let fm = FileManager.default
        #expect(!fm.fileExists(atPath: Fixtures.root.appending(path: "App/Features/Tour").path))
        let recovery = try AppSource.text("App/Features/Settings/SettingsRecoverySection.swift")
        #expect(!recovery.localizedCaseInsensitiveContains("tour"))
        let pt = try catalogValues()
        #expect(pt["See the Tour"] == nil && pt["BOAR tour"] == nil)
    }

    /// About: the sections in order, the hold-to-copy note last, the credits name Amandita.
    @Test func aboutSections() throws {
        let a = try AppSource.text("App/Features/About/AboutScreen.swift")
        let titles = ["What BOAR is", "Your privacy", "Measure it yourself", "Links", "Plugins on", "Knowledge packs", "Core team, on X", "Credits",
                      "Tap or hold an address to copy it. Nothing opens from this page."]
        var at = a.startIndex
        for t in titles {
            let r = try #require(a.range(of: "\"\(t)\"", range: at..<a.endIndex), Comment(rawValue: t))
            at = r.upperBound
        }
        #expect(a.contains("width: 72, height: 72"))
        #expect(a.contains("AboutReport.text("))
        #expect(try AppSource.text("App/Features/About/AboutCredits.swift").contains("Amandita (@AAmandita_)"))
    }
}
