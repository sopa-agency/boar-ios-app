import Foundation
import Testing

/// The Evaluation as an entry, a wizard and a run (Android's EvalWizardScreensTest, 2.2.0, BOAR-97; vaipraonde, 27 Nov:
/// "start a new evaluation or see saved runs ... first which models, then how to evaluate, then go"). iOS reads its
/// SwiftUI sources as Android's tests read its Compose sources.
struct EvalWizardScreensWiringTests {
    private func src(_ name: String) throws -> String { try AppSource.text("App/Features/Evaluation/\(name)") }

    @Test func thePageRoutesToTheWizardARunOrItsResultElseTheEntry() throws {
        let s = try src("EvaluationScreen.swift")
        let wizard = try #require(s.range(of: "if let wizard = controller.wizard {\n                EvalWizardScreen("))
        let run = try #require(s.range(of: "} else if controller.running || controller.opened != nil || controller.runId != nil {\n                EvalRunScreen("))
        let home = try #require(s.range(of: "} else {\n                EvalHome("))
        #expect(wizard.lowerBound < run.lowerBound && run.lowerBound < home.lowerBound)
        // Device Setup is on the entry only, folded (EvalHomeDeviceSetupWiringTests).
        #expect(!s.contains("DeviceSetupSections("))
    }

    @Test func theEntryHasNewEvaluationAndTheSavedRuns() throws {
        let s = try src("EvalHome.swift")
        #expect(s.contains("Text(\"New Evaluation\")"))
        #expect(s.contains("controller.newEvaluation()"))
        #expect(s.contains("EvalSavedRow("))
    }

    @Test func theWizardWalksFourStepsWithAStepperAndCardsModelsTickedAsCheckboxes() throws {
        let s = try src("EvalWizardScreen.swift")
        for step in ["models", "how", "setup", "ready"] { #expect(s.contains("case .\(step): \(step)Step"), "\(step)") }
        #expect(s.contains("ProgressView(value: Double(n + 1), total: Double(total))"))
        #expect(s.contains("checkbox: true"))
        #expect(s.contains("BrowseScreen(controller: models)"))
        #expect(s.contains("ForEach(BenchDepth.allCases"))
        #expect(s.contains("controller.run()"))
        // Back steps back; from Models it leaves the wizard (EvalWizard.back() is nil there): the footer's and the bar's.
        #expect(s.contains("Button(\"Back\") { controller.wizard { $0.back() } }"))
        #expect(try src("EvaluationScreen.swift").contains("controller.wizard { $0.back() }"))
    }

    @Test func theRunShowsProgressAndStopItsResultRunAgain() throws {
        let s = try src("EvalRunScreen.swift")
        #expect(s.contains("action: controller.stop)"))
        #expect(s.contains("action: controller.runAgain)"))
        #expect(s.contains("EvalScorecardSection(card: card)"))
    }

    @Test func itsWordsAreInEnglishAndPortuguese() throws {
        for (k, pt) in [("New Evaluation", "Nova avaliação"), ("Step %lld of %lld · %@", "Passo %1$lld de %2$lld · %3$@"), ("How", "Como"),
                        ("%@ Setup", "Configuração do %@"), ("Which models?", "Quais modelos?"), ("How to evaluate", "Como avaliar"),
                        ("Quick", "Rápida"), ("Medium", "Média"), ("Complete", "Completa"), ("Start", "Começar"), ("Run Again", "Rodar de novo"),
                        ("1 model × %lld questions = %lld answers", "1 modelo × %1$lld perguntas = %2$lld respostas"),
                        ("%lld models × %lld questions = %lld answers", "%1$lld modelos × %2$lld perguntas = %3$lld respostas"),
                        ("Answer %lld of %lld", "Resposta %1$lld de %2$lld"), ("Older questions", "Perguntas antigas")] {
            #expect(try AppSource.portuguese(k) == pt, "\(k)")
        }
    }
}

/// adam, Nov 28, on the X6 (Android's EvalScreensFeedbackTest): the saved runs' scores, the details while running, the
/// answers grouped by topic.
struct EvalScreensFeedbackWiringTests {
    private func src(_ name: String) throws -> String { try AppSource.text("App/Features/Evaluation/\(name)") }

    @Test func eachSavedRunShowsItsScoreAndTrend() throws {
        let c = try src("EvaluationController.swift")
        #expect(c.contains("private(set) var savedScores: [String: Scorecard.RunScore] = [:]"))
        #expect(c.contains("Scorecard.runScore(Scorecard.of(store.rows(run.runId), topics: topics), previous: prev)"))
        let home = try src("EvalHome.swift")
        #expect(home.contains("EvalSavedRow(run: run, current: false, score: controller.savedScores[run.runId], topics: controller.topicsById)"))
        #expect(home.contains("String(localized: \"\\(s.passed)/\\(s.checked) passed\")"))
    }

    @Test func whileRunningTicksSayPassOrFailAndEachTopicsScoreShowsLive() throws {
        let run = try src("EvalRunScreen.swift")
        #expect(run.contains("let card = controller.scorecard.flatMap { controller.running ? nil : $0 } ?? live"))
        // Real green and red (the theme's accent is gold in some themes).
        #expect(run.contains("case .pass: return Self.tickPass") && run.contains("Color(red: 0x22 / 255, green: 0xC5 / 255, blue: 0x5E / 255)"))
        #expect(run.contains("ForEach(live.topics, id: \\.topic)"))
    }

    @Test func theAnswersAreGroupedByModelAndStyleByTopicInsideEachCardNamingItsTopic() throws {
        let run = try src("EvalRunScreen.swift")
        #expect(run.contains("AnswerCards.groups(card)"))
        #expect(run.contains("EvalGroupHeader(group: g, "))
        let row = try AppSource.slice(run, after: "struct EvalAnswerRow: View {", before: "\n}\n")
        #expect(row.contains("EvalText.topicTitle(topics[v.topic])"))
        #expect(row.contains(".lineLimit(open ? nil : 4)"))
        #expect(row.contains("AnswerCards.chips("))
        #expect(row.contains("EvalVerdictBadge(verdict: v.verdict)"))
        // The model is in the header, no longer on every card.
        #expect(!row.contains("configLabel"))
        for (k, pt) in [("✓ Passed", "✓ Passou"), ("✗ Failed", "✗ Falhou"), ("! Known issue", "! Problema conhecido"), ("To read", "Para ler"),
                        ("Skipped", "Pulada"), ("%@ to first word · %@ · %@ tok/s", "%1$@ até a primeira palavra · %2$@ · %3$@ tok/s"),
                        ("%lld passed · %lld failed · %lld known", "%1$lld passaram · %2$lld falharam · %3$lld conhecidos"),
                        ("%@ · task %@ · model %@ · load %@", "%1$@ · tarefa %2$@ · modelo %3$@ · carga %4$@"), ("Succinct", "Sucinto"),
                        ("Deep Research", "Pesquisa Profunda")] {
            #expect(try AppSource.portuguese(k) == pt, "\(k)")
        }
    }

    /// The scorecard names each topic by its title (2.2.0); an old run's topic the app no longer has: "Older questions".
    @Test func theScorecardShowsTopicTitles() throws {
        let card = try src("EvalScorecardSection.swift")
        #expect(card.contains("Text(verbatim: EvalText.topicTitle(line))") && !card.contains("Text(verbatim: line.topic)"))
        #expect(try src("EvalHome.swift").contains("line?.title(pt: pt) ?? String(localized: \"Older questions\")"))
    }
}

/// adam, 2 Dec: "add a close button on evaluation, so we do not need to go back back back" (Android's EvalCloseButtonTest).
struct EvalCloseButtonWiringTests {
    private func src(_ name: String) throws -> String { try AppSource.text("App/Features/Evaluation/\(name)") }

    @Test func everyEvaluationPageGetsTheCloseButtonNotWhileRunning() throws {
        let s = try src("EvaluationScreen.swift")
        #expect(s.contains("if !controller.running {\n                ToolbarItem(placement: .cancellationAction) {\n                    SheetCloseButton(action: exit)"))
    }

    @Test func closingLeavesForTheChatAndResetsEvaluationToItsHome() throws {
        let s = try src("EvaluationScreen.swift")
        let exit = try AppSource.slice(s, after: "private func exit() {", before: "\n    }\n")
        #expect(exit.contains("controller.leave()") && exit.contains("model.selection = model.chat?.sessionId.map { .session($0) } ?? .newChat"))
        let c = try src("EvaluationController.swift")
        let leave = try AppSource.slice(c, after: "func leave() {", before: "func closeOpened()")
        #expect(leave.contains("if running { return }") && leave.contains("wizard = nil") && leave.contains("closeOpened()"))
    }

    /// A saved run still loading when ✕ closes Evaluation is dropped, not shown on the next visit. iOS's New evaluation
    /// reads the models it already has, at once, and its plan is dropped by `plansSameAs` once the wizard is gone.
    @Test func closingDropsASavedRunStillLoading() throws {
        let c = try src("EvaluationController.swift")
        #expect(try AppSource.slice(c, after: "func leave() {", before: "func closeOpened()").contains("pageLoad += 1"))
        let open = try AppSource.slice(c, after: "func open(_ runId: String) {", before: "func leave() {")
        #expect(open.contains("let load = pageLoad") && open.contains("guard pageLoad == load,"))
        #expect(try AppSource.slice(c, after: "private func replanWizard() {", before: "nonisolated private static func lastDeepRows(").contains("guard w.plansSameAs(wizard) else { return }"))
    }
}

/// Back while a run goes stays and says to stop first (adam, 30 Nov; Android's RunBack in EvalRun.kt).
struct EvalBackWiringTests {
    @Test func backStepsBackInsideTheEvaluationAndNeverLeavesARun() throws {
        let s = try AppSource.text("App/Features/Evaluation/EvaluationScreen.swift")
        #expect(s.contains(".navigationBarBackButtonHidden(!home)"))
        let back = try AppSource.slice(s, after: "private func back() {", before: "\n    }\n\n")
        #expect(back.contains("switch RunBack.onBack(running: controller.running) {"))
        #expect(back.contains("case .stopFirst: toast = String(localized: \"Stop the evaluation first\")"))
        #expect(back.contains("case .leave: controller.closeOpened()"))
        #expect(try AppSource.portuguese("Stop the evaluation first") == "Pare a avaliação primeiro")
    }
}

/// adam, Nov 28, on the X6: "i selected custom on evaluation, but it started without asking me the options" (Android's
/// EvalCustomSetupTest; wizard spec step 5, BOAR-82): Custom opens the engine rows as a draft for this run only; the run
/// loads its models with it; the chat's own setup is not touched; the saved run records the setup it used.
struct EvalCustomSetupWiringTests {
    @Test func customShowsTheEngineRowsAsADraft() throws {
        let w = try AppSource.text("App/Features/Evaluation/EvalWizardScreen.swift")
        #expect(w.contains("EngineTweakRows(services: controller.services, bridge: bridge, draft: d) { next in controller.wizard { $0.editDraft { _ in next } } }"))
    }

    @Test func aDraftNeverWritesTheChatsSettingsOrReloadsItsModel() throws {
        let rows = try AppSource.slice(AppSource.text("App/Features/Settings/EngineTweaksScreen.swift"), after: "struct EngineTweakRows: View {", before: "private func binding<")
        #expect(rows.contains("var draft: EngineTweaks? = nil") && rows.contains("var onDraft: ((EngineTweaks) -> Void)? = nil"))
        let save = try AppSource.slice(rows, after: "private func save(_ next: EngineTweaks) {", before: "\n    }\n")
        let draft = try #require(save.range(of: "if let onDraft { onDraft(next); return }"))
        let chat = try #require(save.range(of: "services.settings.engineTweaks = next"))
        #expect(draft.lowerBound < chat.lowerBound)
        #expect(try AppSource.portuguese("Used for this evaluation only. The chat keeps its own setup.") == "Usada só nesta avaliação. O chat mantém a configuração dele.")
    }

    @Test func theRunLoadsItsModelsWithTheRunsSetupAndRecordsIt() throws {
        let c = try AppSource.text("App/Features/Evaluation/EvaluationController.swift")
        #expect(c.contains("let runSetup = w.setup") && c.contains("start(configs, plan.queries, requestId: nil, plan: plan, tweaks: runSetup)"))
        #expect(c.contains("topics: topicsById, tweaks: tweaks)"))
        let runner = try AppSource.text("App/Features/Evaluation/EvalRunner.swift")
        #expect(runner.contains("var tweaks: EngineTweaks?"))
        #expect(runner.contains("let runTweaks = info.tweaks ?? EngineTweaks()"))
        #expect(runner.contains("let params = runTweaks.resolve(services.topology, totalRamBytes: services.totalRamBytes).params"))
        // android DeviceEvalRunner: Deep Research's time limits are the run's setup (tweaks::stageTimeoutMs, ::writeUpTimeoutMs).
        #expect(runner.contains("contextTokens: params.nCtx), tweaks: runTweaks)"))
        #expect(!runner.contains("= EngineTweaks().resolve"))
        #expect(runner.contains("requestId: info.requestId, tweaks: info.tweaks)"))
    }
}

/// Wizard step 5 (Android's SetupForChatTest, its screen's half; adam, Nov 28: "ok"): a run with a Custom setup the chat
/// doesn't have offers "Use This Setup in Chat"; one tap makes it the chat's, said first.
struct SetupForChatWiringTests {
    @Test func aCustomRunOffersItsSetupToTheChat() throws {
        let c = try AppSource.text("App/Features/Evaluation/EvaluationController.swift")
        #expect(c.contains("setupOffer = SetupForChat.offer(run: runSetup, chat: services.settings.engineTweaks)"))
        #expect(c.contains("setupOffer = SetupForChat.offer(run: meta.tweaks, chat: services.settings.engineTweaks)"))
        let use = try AppSource.slice(c, after: "func useSetupInChat() {", before: "\n    }\n")
        for k in ["services.settings.engineTweaks = t", "if !t.isAuto { services.vault.record { $0.tweaksChanged = true } }", "services.reloadForTweaks()", "setupOffer = nil"] {
            #expect(use.contains(k), "\(k)")
        }
        let run = try AppSource.text("App/Features/Evaluation/EvalRunScreen.swift")
        let said = try #require(run.range(of: "toast = String(localized: \"The chat now uses this setup.\")"))
        let used = try #require(run.range(of: "controller.useSetupInChat()"))
        #expect(said.lowerBound < used.lowerBound)
        for (k, pt) in [("Use This Setup in Chat", "Usar esta configuração no chat"), ("The chat now uses this setup.", "O chat agora usa esta configuração."),
                        ("This run used its own engine setup%@. The chat still uses its own.", "Esta rodada usou sua própria configuração do motor%@. O chat continua com a dele.")] {
            #expect(try AppSource.portuguese(k) == pt, "\(k)")
        }
    }
}

/// Android's RunScoreCacheTest, its third case: the controller reads each saved run's score through the cache.
struct RunScoreCacheWiringTests {
    @Test func theControllerReadsScoresThroughTheCache() throws {
        let c = try AppSource.text("App/Features/Evaluation/EvaluationController.swift")
        #expect(c.contains("private let scoreCache = RunScoreCache<Scorecard.RunScore>()"))
        #expect(c.contains("scoreCache.get(run, previous: previous)"))
    }
}

/// adam, 27 Nov (Android's EvalSaveOnPhoneTest): JSONL and CSV are saved on the device (Save as), not handed to the share
/// sheet; named after the run's start in the device's time (ExportNameTests).
struct EvalSaveOnDeviceWiringTests {
    @Test func jsonlAndCsvOpenSaveAsNoShareSheet() throws {
        let screen = try AppSource.text("App/Features/Evaluation/EvaluationScreen.swift")
        #expect(screen.contains(".fileExporter(") && screen.contains("controller.exportName(jsonl: $0.jsonl)"))
        let c = try AppSource.text("App/Features/Evaluation/EvaluationController.swift")
        #expect(c.contains("func exportDocument(jsonl: Bool) -> EvalExportDocument?"))
        #expect(c.contains("ExportName.of(runId, jsonl ? \"jsonl\" : \"csv\")"))
        for f in try AppSource.swiftFiles(under: "App/Features/Evaluation") { #expect(try !AppSource.text(f).contains("exportFile("), "\(f)") }
        #expect(try !AppSource.text("App/Features/Evaluation/EvalShareMenu.swift").contains("Rows as JSONL"))
        #expect(try AppSource.portuguese("Saved on the %@.") == "Salvo no %@.")
        #expect(try AppSource.portuguese("Couldn't save the file.") == "Não deu para salvar o arquivo.")
    }
}

/// The wizard's split left Device Setup out of the home page once (Android's EvalHomeDeviceSetupTest); it is back, folded,
/// under the saved runs. Not while a run goes (DeviceSetupTest, CodeRabbit): the home page never shows then, the wizard
/// closes when the run starts and can't open or change while one runs.
struct EvalHomeDeviceSetupWiringTests {
    @Test func theHomePageHasDeviceSetupFolded() throws {
        let home = try AppSource.text("App/Features/Evaluation/EvalHome.swift")
        let runs = try #require(home.range(of: "ForEach(controller.saved)"))
        let toggle = try #require(home.range(of: "SectionToggle(title: \"Device Setup\", open: $setupOpen)"))
        #expect(runs.lowerBound < toggle.lowerBound)
        #expect(home.contains("if setupOpen { DeviceSetupSections(services: controller.services, bridge: bridge) }"))
    }

    @Test func notWhileARunIsGoing() throws {
        let c = try AppSource.text("App/Features/Evaluation/EvaluationController.swift")
        let run = try AppSource.slice(c, after: "    func run() {", before: "\n    }\n")
        #expect(run.contains("wizard = nil") && run.contains("canRunAgain = true"))
        #expect(try AppSource.slice(c, after: "func newEvaluation() {", before: "\n    }\n").contains("if running { return }"))
        #expect(try AppSource.slice(c, after: "func wizard(_ change:", before: "\n    }\n").contains("if running { return }"))
    }
}

/// Android's EvalExpectedLabelTest (adam, 27 Nov): the expected time names no test phone ("from the F3's medians").
struct EvalExpectedLabelTests {
    @Test func withoutARunOnThisDeviceItSaysTypicalTimings() throws {
        #expect(try AppSource.portuguese("from typical timings") == "por tempos típicos")
        let catalog = try #require(JSONSerialization.jsonObject(with: Data(AppSource.text("App/Resources/Localizable.xcstrings").utf8)) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: Any])
        let f3 = try Regex("\\bF3\\b")
        #expect(strings.keys.filter { $0.contains(f3) }.isEmpty)
    }
}

/// Android's EvalWizardTest "a change to what runs drops the plan, so Start waits for the new one" (CodeRabbit): a
/// selection change kept the old plan until `replanWizard()` finished, and a run takes any plan, so model A's plan could
/// run while B was ticked.
struct EvalWizardDropsThePlanWiringTests {
    @Test func aChangeToWhatRunsDropsThePlanSoStartWaitsForTheNewOne() throws {
        let c = try AppSource.text("App/Features/Evaluation/EvaluationController.swift")
        let body = try AppSource.slice(c, after: "func wizard(_ change: (EvalWizard) -> EvalWizard?) {", before: "\n    }\n")
        #expect(body.contains("let same = after?.plansSameAs(before) ?? false"))
        #expect(body.contains("if !same {\n            plan = nil\n            estimate = nil\n        }"))
        #expect(body.contains("if after != nil && !same { replanWizard() }"))
        let screen = try AppSource.text("App/Features/Evaluation/EvalWizardScreen.swift")
        #expect(screen.contains(".disabled(chatBusy || controller.plan == nil)"))
    }
}
