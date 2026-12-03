#if DEBUG
import SwiftUI

/// `-uiScreen <name>`: puts the running app on that screen once it is ready, without a tap.
///
/// setup, setup-model, setup-knowledge, setup-run (the recommended package, installed without taps; with
/// `-uiResetLibrary YES` it first removes the indexed seed articles and the collection files, never models, chats or
/// documents; `-uiResetLibrary index` removes only the indexed seed articles), setup-install, setup-index, setup-tour (`-uiTourPage n` picks the page), chat-empty, chat-error, chat-no-model, chat-load-crash, chat, chat-top, chat-streaming, chat-retrieving, chat-research,
/// sidebar, citation-sheet, receipt, tone-sheet, models, model-detail, models-downloading, models-browse, documents,
/// settings, settings-advanced, settings-engine, device-info, evaluation, about, lock.
@MainActor
enum DebugRouter {
    static func apply(_ model: AppModel) async {
        if let file = DebugLaunch.importFile, await waitReady(model) {
            model.selection = .screen(.documents)
            model.documents?.importFiles([URL(filePath: file)], name: "Test Import")
        }
        guard let screen = DebugLaunch.screen else { return }
        if screen.hasPrefix("setup") {
            await setup(screen, model)
            return
        }
        guard await waitReady(model) else { return }
        // The split view has to be on screen before a selection change reaches `onChange`.
        try? await Task.sleep(for: .milliseconds(700))
        switch screen {
        case "chat", "chat-top", "citation-sheet", "receipt", "tone-sheet":
            await openFirstSession(model)
        case "chat-streaming":
            await openFirstSession(model)
            model.chat?.debugShowAnswering(question: DemoContent.liveQuestion, partial: DemoContent.liveText, activity: .generating, deepResearch: false)
        case "chat-retrieving":
            await openFirstSession(model)
            model.chat?.debugShowAnswering(question: DemoContent.liveQuestion, partial: "", activity: .retrieving, deepResearch: false)
        case "chat-research":
            await openFirstSession(model)
            model.chat?.debugShowAnswering(question: DemoContent.liveQuestion, partial: "", activity: .researching(.researching, index: 2, count: 4), deepResearch: true)
        case "chat-error", "chat-no-model":
            await openFirstSession(model)
            model.chat?.debugShowFailure(question: DemoContent.liveQuestion, noModel: screen == "chat-no-model")
        case "chat-load-crash":
            model.chat?.debugShowLoadCrash()
        case "models", "model-detail": model.selection = .screen(.models)
        case "models-downloading":
            model.models?.debugShowDownload()
            model.selection = .screen(.models)
        case "models-browse":
            model.models?.debugShowBrowse(DemoContent.repos)
            model.selection = .screen(.models)
        case "documents": model.selection = .screen(.documents)
        case "settings", "settings-engine", "settings-advanced", "device-info": model.selection = .screen(.settings)
        case "evaluation": model.selection = .screen(.evaluation)
        case "about": model.selection = .screen(.about)
        default: break
        }
        if let scroll = DebugLaunch.scroll {
            // Lists fill in lazily: a second pass lands on the right offset once the rows are there.
            try? await Task.sleep(for: .seconds(2.2))
            #if canImport(UIKit)
            DebugScroll.scroll(to: scroll)
            try? await Task.sleep(for: .milliseconds(500))
            DebugScroll.scroll(to: scroll)
            #endif
        }
    }

    private static func setup(_ screen: String, _ model: AppModel) async {
        guard await waitPhase(model, { if case .launching = $0 { false } else { true } }) else { return }
        // Not a fresh phone (no -uiDemo): the wizard again, as Settings → Recovery opens it.
        if case .ready = model.phase { model.reopenSetup() }
        try? await Task.sleep(for: .milliseconds(500))
        if screen == "setup-install" || screen == "setup-index" || screen == "setup-tour" {
            model.setup?.debugShowInstall(indexing: screen == "setup-index")
            return
        }
        let steps = screen == "setup-model" ? 1 : screen == "setup-knowledge" || screen == "setup-run" ? 2 : 0
        for _ in 0..<steps { model.setup?.next() }
        if screen == "setup-run", let reset = UserDefaults.standard.string(forKey: "uiResetLibrary"), let services = model.services {
            _ = try? await services.background { s in
                _ = try? s.knowledgeBase.deleteSeedChunksWithPrefix("")
                for a in s.catalog.models where reset != "index" && (a.kind == .corpus || a.kind == .index) {
                    try? FileManager.default.removeItem(at: s.fileOf(a))
                }
            }
            model.setup?.refreshPlans()
            try? await Task.sleep(for: .seconds(1))
        }
        if screen == "setup-run", let flow = model.setup {
            // Waits for the plans (free space, recommendation), then taps Download.
            while flow.plans.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
            try? await Task.sleep(for: .seconds(1))
            flow.install()
        }
    }

    private static func openFirstSession(_ model: AppModel) async {
        var waited = 0
        while model.sessions.isEmpty && waited < 50 {
            try? await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
        guard let first = model.sessions.first else { return }
        model.selection = .session(first.id)
        waited = 0
        while (model.chat?.messages.isEmpty ?? true) && waited < 50 {
            try? await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
    }

    private static func waitReady(_ model: AppModel) async -> Bool {
        await waitPhase(model) { if case .ready = $0 { true } else { false } }
    }

    private static func waitPhase(_ model: AppModel, _ wanted: (AppModel.Phase) -> Bool) async -> Bool {
        for _ in 0..<100 {
            if wanted(model.phase) { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }
}
#endif
