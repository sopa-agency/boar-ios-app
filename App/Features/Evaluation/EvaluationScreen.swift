import BoarAnswer
import BoarCore
import SwiftUI

/// The Evaluation (android `EvaluationScreen.kt`, 2.2.0, BOAR-97; vaipraonde, 27 Nov: "start a new evaluation or see
/// saved runs ... first which models, then how to evaluate, then go"): the entry (EvalHome), the wizard
/// (EvalWizardScreen), a run and its result (EvalRunScreen). Results save as they come; they leave the device only through
/// Save as or the traces' share sheet.
///
/// Back steps back inside it as on Android: the wizard a step, the run page to the entry, never while a run goes ("Stop
/// the evaluation first"). ✕ leaves for the chat from any page but a running one (adam, 2 Dec).
struct EvaluationScreen: View {
    @Environment(AppModel.self) private var model
    let controller: EvaluationController
    let chatBusy: Bool
    @State private var bridge: SettingsBridge
    @State private var confirmDelete: String?
    @State private var toast: String?
    @State private var document: EvalExportDocument?

    init(controller: EvaluationController, chatBusy: Bool) {
        self.controller = controller
        self.chatBusy = chatBusy
        _bridge = State(initialValue: SettingsBridge(settings: controller.services.settings))
    }

    /// The page shown: the entry when nothing else is.
    private var home: Bool { controller.wizard == nil && !(controller.running || controller.opened != nil || controller.runId != nil) }

    var body: some View {
        GroupedList {
            if let wizard = controller.wizard {
                EvalWizardScreen(controller: controller, wizard: wizard, bridge: bridge, chatBusy: chatBusy)
            } else if controller.running || controller.opened != nil || controller.runId != nil {
                EvalRunScreen(controller: controller, confirmDelete: $confirmDelete, toast: $toast, document: $document)
            } else {
                EvalHome(controller: controller, bridge: bridge, confirmDelete: $confirmDelete)
            }
        }
        .readableWidth(760)
        .safeAreaInset(edge: .bottom) {
            if let wizard = controller.wizard {
                EvalWizardFooter(controller: controller, wizard: wizard, chatBusy: chatBusy)
            }
        }
        .navigationTitle(AppScreen.evaluation.title)
        .inlineNavigationTitle()
        .navigationBarBackButtonHidden(!home)
        .toolbar {
            if !home {
                ToolbarItem(placement: .navigation) {
                    Button("Back", systemImage: "chevron.backward", action: back)
                }
            }
            if controller.runId != nil && !controller.running {
                ToolbarItem(placement: .primaryAction) {
                    EvalShareMenu(controller: controller, configs: controller.summary.configs)
                }
            }
            // ✕ on every Evaluation page: out to the chat at once, not page by page (adam, 2 Dec). Hidden while a run goes.
            if !controller.running {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton(action: exit)
                }
            }
        }
        .overlay(alignment: .top) { ToastView(message: $toast).padding(.top, 8) }
        .animation(.default, value: toast)
        .fileExporter(isPresented: Binding(get: { document != nil }, set: { if !$0 { document = nil } }), document: document,
                      contentType: document?.contentType ?? .data, defaultFilename: document.map { controller.exportName(jsonl: $0.jsonl) }) { result in
            switch result {
            case .success: toast = String(localized: "Saved on the \(Platform.deviceNoun).")
            case .failure: toast = String(localized: "Couldn't save the file.")
            }
            document = nil
        }
        .confirmationDialog("Delete this run?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible, presenting: confirmDelete) { id in
            Button("Delete", role: .destructive) {
                controller.delete(id)
                confirmDelete = nil
            }
            Button("Cancel", role: .cancel) { confirmDelete = nil }
        } message: { _ in
            Text("Its answers are deleted from this \(Platform.deviceNoun) and can't be brought back. Exports you made are kept.")
        }
        // "Use This Setup in Chat" changed the chat's engine: Device Setup reads it again.
        .onChange(of: controller.setupOffer) { bridge.touch() }
        .onAppear {
            controller.load()
            // Runs started from a connected computer since the page was last open show up too.
            controller.refreshSaved()
            controller.startPolling()
            #if DEBUG
            if DebugLaunch.demo && DebugLaunch.isScreen("evaluation") { controller.debugShowDemo() }
            if DebugLaunch.demo && DebugLaunch.isScreen("evaluation-preset") { controller.debugShowPresetDemo() }
            if DebugLaunch.demo && DebugLaunch.isScreen("evaluation-wizard") { controller.debugShowWizard() }
            #endif
        }
        .onDisappear {
            #if !DEBUG
            controller.stopPolling()
            #endif
            // Device Setup may have changed technical details, the engine setup or the model, as Settings could.
            Task { await model.chat?.refreshSettings() }
        }
    }

    /// Back inside the Evaluation (android BackHandler): the wizard a step (from Models it closes), a run's page to the
    /// entry; while a run goes it stays and says to stop first (adam, 30 Nov: "the back button doesn't work while running").
    private func back() {
        if controller.wizard != nil {
            controller.wizard { $0.back() }
            return
        }
        switch RunBack.onBack(running: controller.running) {
        case .stopFirst: toast = String(localized: "Stop the evaluation first")
        case .leave: controller.closeOpened()
        }
    }

    /// ✕: Evaluation resets to its home and the chat shows.
    private func exit() {
        controller.leave()
        model.selection = model.chat?.sessionId.map { .session($0) } ?? .newChat
    }
}
