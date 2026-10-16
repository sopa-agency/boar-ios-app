import BoarAnswer
import BoarModels
import SwiftUI

/// The chat (ChatScreen.tsx / ChatHeader.tsx): what BOAR is doing (or the model) under the title, the empty state with
/// suggestions, the streaming conversation, and the composer.
struct ChatView: View {
    @Environment(AppModel.self) private var model
    @Bindable var chat: ChatController

    @State private var input = ""
    @State private var showingTones = false
    @State private var openSource: ChatSource?
    @State private var voice = VoiceInputController()
    @FocusState private var composerFocused: Bool
    @Environment(\.scenePhase) private var scenePhase

    /// The mic shows when voice input is on in Settings and this iPhone has the on-device transcriber.
    private var voiceOn: Bool { chat.services.settings.voiceInputEnabled && VoiceInputController.supported }

    /// While answering, the current step ("Searching your library…"); otherwise the model answering on this iPhone.
    private var subtitle: String {
        if chat.isAnswering {
            let step = chat.stopping ? String(localized: "Stopping…") : chat.activity?.label ?? String(localized: "Answering…")
            if chat.technicalDetails, chat.activity == .generating, let tps = chat.liveTokPerSec {
                return "\(step) · \(String(localized: "\(Receipt.rate(tps)) tok/s"))"
            }
            return step
        }
        if chat.loadingModel { return String(localized: "Loading the model…") }
        guard let name = chat.modelName, !chat.noModel else { return String(localized: "No answer model") }
        return String(localized: "\(name) · on this iPhone")
    }

    var body: some View {
        Group {
            if chat.messages.isEmpty {
                ChatEmptyState(suggestions: chat.suggestions, noModel: chat.noModel, chat: chat, onAsk: send, onFill: fill)
            } else {
                ChatConversation(chat: chat, onReuse: reuse, onOpenSource: open)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaBar(edge: .bottom) {
            Composer(text: $input, focused: $composerFocused, toneSymbol: chat.currentTone.symbol, toneLabel: chat.currentTone.label,
                     deepResearch: chat.deepResearch, answering: chat.isAnswering, stopping: chat.stopping,
                     onSend: sendInput, onStop: chat.stop, onTones: showTones, voice: voiceOn ? voice : nil)
        }
        .navigationTitle(Text(verbatim: "BOAR"))
        .navigationSubtitle(Text(subtitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ChatToolbar(chat: chat, onNewChat: model.newChat)
        }
        .sheet(isPresented: $showingTones) { ToneSheet(chat: chat) }
        .sheet(item: $openSource) { source in
            SourceSheet(source: source, technicalDetails: chat.technicalDetails)
        }
        .debugChatSheets(source: $openSource, tones: $showingTones, chat: chat)
        .overlay(alignment: .top) { ToastView(message: $chat.toast) }
        // Haptic feedback (Settings → Display): a tap on send, a success when the answer is done.
        .sensoryFeedback(.impact(weight: .light), trigger: chat.messages.count) { old, new in
            new > old && chat.services.settings.hapticsEnabled
        }
        .sensoryFeedback(.success, trigger: chat.isAnswering) { was, now in
            was && !now && chat.services.settings.hapticsEnabled
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { voice.cancel() }
        }
    }

    private func showTones() {
        showingTones = true
    }

    private func open(_ source: ChatSource) {
        openSource = source
    }

    private func fill(_ text: String) {
        input = text
        composerFocused = true
    }

    private func reuse(_ text: String) {
        fill(text)
        chat.toast = String(localized: "Question copied to the input")
    }

    private func sendInput() {
        send(input)
    }

    private func send(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !chat.isAnswering else { return }
        voice.cancel()
        chat.send(text)
        input = ""
        // The answer gets the whole screen: the keyboard closes on send.
        composerFocused = false
    }
}
