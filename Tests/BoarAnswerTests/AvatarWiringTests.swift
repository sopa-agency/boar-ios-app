import BoarCore
import Foundation
import Testing

/// The Swift app's side of Android's AvatarRulesTest, PinAvatarTest, FirstAnswerUnlockTest and ThemesOpenTest: the tests
/// that read Android's Kotlin UI source read the app's Swift source here (see `AppSource`). The rules themselves are in
/// BoarCoreTests/AvatarRulesTests.
@Suite struct AvatarWiringTests {
    @Test func theAppRecordsPluginAnswersDrawingsAndPacksAddedAfterSetup() throws {
        let chat = try AppSource.text("App/Sources/Model/ChatController.swift")
        #expect(chat.contains("Vault.countsAsPlugin("))
        #expect(chat.contains("plugin: plugin"))
        let vault = try AppSource.text("App/Sources/Services/TruffleVault.swift")
        #expect(vault.contains("Vault.pluginAnswered("))
        let designer = try AppSource.text("App/Features/Labs/Plugins/DesignerLab.swift")
        #expect(designer.contains("$0.drawings += 1"))
        let models = try AppSource.text("App/Features/Models/ModelsController.swift")
        #expect(models.contains("$0.addedPacks += 1"))
        // An update replaces a pack already counted: only a new one counts.
        #expect(models.contains("!wasOutdated"))
    }

    // CodeRabbit, PR 166 - in Deep Research and a recap the model gets the system prompt, not the tool prompt: a safety
    // plugin's context kept there isn't read, so it isn't the plugin's answer. A shown instant answer still counts.
    @Test func aPluginsContextDeepResearchNeverReadsEarnsNoCredit() throws {
        let chat = try AppSource.text("App/Sources/Model/ChatController.swift")
        #expect(chat.contains("let toolRead = !(way == .research || way == .recap) || instant != nil"))
        #expect(chat.contains("toolRead && Vault.countsAsPlugin("))
    }

    @Test func everyRuleAnAvatarUsesHasItsClueInEnglishAndPortuguese() throws {
        let copy = try AppSource.text("App/Features/Vault/AvatarCopy.swift")
        for rule in Set(Vault.rules.map(\.rule)) {
            #expect(copy.contains("case .\(rule.rawValue):"), "\(rule)")
        }
        // The Portuguese of the new clues and of the changed pack ones (Android's values-pt).
        for (english, pt) in [("5 answers.", "5 respostas."), ("15 answers.", "15 respostas."), ("30 answers.", "30 respostas."),
                              ("Let a plugin answer for you.", "Deixe um plugin responder por você."),
                              ("Get answers from three different plugins.", "Receba respostas de três plugins diferentes."),
                              ("Draw a picture with Designer.", "Desenhe uma imagem com o Designer."),
                              ("Add a knowledge pack from Knowledge.", "Adicione um pacote em Conhecimento."),
                              ("Add two knowledge packs from Knowledge.", "Adicione dois pacotes em Conhecimento."),
                              ("Classic Boar", "Boar Clássico")] {
            #expect(try AppSource.portuguese(english) == pt, "\(english)")
        }
    }

    // adam on the F3 (Dec 3): the first answer showed "Guardião Solar", not the mascot. Both unlock on a first answer with
    // sources; they come out in `Vault.rules` order, mascot first, and the app shows them in one message.
    @Test func aFirstAnswerWithSourcesUnlocksTheMascotFirstThenTheSolarGuardianInOneMessage() throws {
        let day = Vault.Day(year: 2026, month: 12, day: 3)
        let before = Vault.apply(Vault.State(), facts: Vault.Facts(), today: day, now: 0).state
        let fresh = Vault.apply(before, facts: Vault.Facts(answers: 1, sourcedAnswers: 1), today: day, now: 1).fresh
        #expect(fresh.first == "mascot")
        #expect(fresh.contains("guardian"))
        // The app keeps them together for one message.
        let vault = try AppSource.text("App/Sources/Services/TruffleVault.swift")
        #expect(vault.contains("private(set) var fresh: [[String]]"))
        let banner = try AppSource.text("App/Features/Vault/FreshAvatarBanner.swift")
        #expect(banner.contains(#"String(localized: "Unlocked: \(names)")"#))
        #expect(banner.contains("vault.equip(id)"))
        #expect(try AppSource.portuguese("Unlocked: %@") == "Desbloqueado: %@")
    }

    // adam, Dec 3: "on PIN, show the selected boar avatar". The lock screen wears the equipped boar, BOAR's own mascot until
    // one is equipped, and follows a new equip.
    @Test func theLockScreenShowsTheEquippedBoarFallingBackToBoarsOwn() throws {
        let lock = try AppSource.text("App/Features/Security/LockScreen.swift")
        #expect(lock.contains("Mascot(size: 64, circle: true)"))
        #expect(lock.contains(".environment(\\.truffle, model.services?.vault.equipped)"))
        // The mascot is the equipped avatar, else BOAR's own picture; `equipped` follows the vault's observable state.
        let art = try AppSource.text("App/Sources/Theme/TruffleArt.swift")
        #expect(art.contains("id.flatMap(image) ?? Image(decorative: original)"))
        let mascot = try AppSource.text("App/Features/Shared/Mascot.swift")
        #expect(mascot.contains(#"TruffleArt.image(truffle, or: "Brand/mascot")"#))
        let vault = try AppSource.text("App/Sources/Services/TruffleVault.swift")
        #expect(vault.contains("var equipped: String? { enabled ? icon : nil }"))
        // The lock's own window gets the model, hence the vault.
        let root = try AppSource.text("App/Features/Root/RootView.swift")
        #expect(try AppSource.slice(root, after: ".lockWindow(", before: "#endif").contains(".environment(model)"))
    }

    // adam, Dec 3: "make all themes unlocked and selectable like any other selection. Just the boar avatar that the user
    // unlocks from usage." Every theme is listed and applies, with no locked count and no dependence on Boar Avatars.
    @Test func theThemePickerListsEveryThemeWithNoLockedLineAndNoBoarAvatarsGate() throws {
        let model = try AppSource.text("App/Sources/Model/AppModel.swift")
        #expect(model.contains("var themeChoices: [ThemeChoice] { ThemeChoice.choices(current: theme) }"))
        #expect(model.contains("var theme: ThemeChoice { chosenTheme }"))
        // The theme part of the section; the Boar Avatar row below it reads the vault on purpose.
        let displayFile = try AppSource.text("App/Features/Settings/SettingsDisplaySection.swift")
        let display = String(displayFile[..<(try #require(displayFile.range(of: "/// The Boar Avatar row")).lowerBound)])
        for gone in ["more themes", "unlocked by", "ThemeTokens.available", "vault.state"] {
            #expect(!display.contains(gone), "\(gone)")
        }
        let tokens = try AppSource.text("Sources/BoarCore/ThemeTokens.swift")
        for gone in ["static let open", "byAvatar", "starter", "func available", "func shows"] {
            #expect(!tokens.contains(gone), "\(gone)")
        }
        let vault = try AppSource.text("App/Sources/Services/TruffleVault.swift")
        #expect(!vault.contains("grantTheme"))
    }

    @Test func noLockedThemesStringAndTheGuideSaysEveryThemeIsAvailable() throws {
        for key in ["%lld more themes are unlocked by plugins and avatars.", "%lld more themes are unlocked by Labs and avatars."] {
            #expect(try AppSource.portuguese(key) == nil)
        }
        let en = try AppSource.text("App/Resources/Data/boar-guide-en.md")
        let pt = try AppSource.text("App/Resources/Data/boar-guide-pt.md")
        #expect(en.contains("Every theme is always available") && !en.contains("more themes open") && !en.contains("bring new themes"))
        #expect(pt.contains("Todos os temas estão sempre disponíveis") && !pt.contains("outros temas aparecem") && !pt.contains("trazem temas novos"))
        #expect(en.contains("the menu and the PIN screen") && pt.contains("no menu e na tela do PIN"))
    }
}
