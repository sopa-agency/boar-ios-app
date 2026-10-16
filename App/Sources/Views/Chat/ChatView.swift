import BoarAnswer
import BoarModels
import SwiftUI

/// The chat (ChatScreen.tsx / ChatHeader.tsx): the model and connection in the title, the status strips, the empty
/// state with suggestions, the streaming conversation, and the composer.
struct ChatView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.boarTheme) private var theme
    let chat: ChatController

    @State private var input = ""
    @State private var showingTones = false
    @State private var openSource: ChatSource?
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var voice = VoiceInputController()
    @FocusState private var composerFocused: Bool
    @Environment(\.scenePhase) private var scenePhase

    /// The mic shows when voice input is on in Settings and this iPhone has the on-device transcriber.
    private var voiceOn: Bool { chat.services.settings.voiceInputEnabled && VoiceInputController.supported }

    var body: some View {
        Group {
            if chat.messages.isEmpty {
                ChatEmptyState(suggestions: chat.suggestions, noModel: chat.noModel, onAsk: send, onFill: { input = $0; composerFocused = true })
            } else {
                conversation
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { AmbientBackground() }
        .safeAreaInset(edge: .top, spacing: 0) { banners }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Composer(text: $input, focused: $composerFocused, toneIcon: chat.currentTone.icon, answering: chat.isAnswering,
                     stopping: chat.stopping, onSend: { send(input) }, onStop: chat.stop, onTones: { showingTones = true },
                     voice: voiceOn ? voice : nil)
        }
        .navigationTitle(Text(verbatim: "BOAR"))
        .navigationSubtitle(Text(chat.modelLabel ?? String(localized: "Local model")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(isPresented: $showingTones) { ToneSheet(chat: chat) }
        .sheet(item: $openSource) { SourceSheet(source: $0) }
        .overlay(alignment: .top) { ToastView(message: Binding(get: { chat.toast }, set: { chat.toast = $0 })) }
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
        .onChange(of: chat.messages.count) { _, _ in
            withAnimation(.smooth) { position.scrollTo(edge: .bottom) }
        }
    }

    private var conversation: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                ForEach(chat.messages) { message in
                    MessageRow(message: message, chat: chat, onReuse: { input = $0; composerFocused = true; chat.toast = String(localized: "Question copied to the input") },
                               onOpenSource: { openSource = $0 })
                        .id(message.id)
                }
                if let error = chat.error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(BrandFont.subtext)
                        .foregroundStyle(theme.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition($position)
        // Keeps the end of the streaming answer in view unless the reader scrolled up.
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder private var banners: some View {
        VStack(spacing: 0) {
            if chat.deepResearch && !chat.researchBannerHidden {
                StatusStrip(symbol: "flask", text: "Deep Research: decompose, search locally, synthesize", tint: theme.accentSecondary) {
                    chat.hideResearchBanner()
                }
            }
            if chat.loadingModel {
                StatusStrip(symbol: nil, text: "Loading the model on this iPhone…", tint: theme.accent, onClose: nil)
            }
            if let crash = chat.loadCrash {
                StatusStrip(symbol: "exclamationmark.triangle",
                            text: crash.fallbackLabel.isEmpty
                                ? "\(crash.crashedLabel) closed the app while loading (not enough memory). Pick a smaller model in Models."
                                : "\(crash.crashedLabel) closed the app while loading (not enough memory), so BOAR is answering with \(crash.fallbackLabel).",
                            tint: theme.warning) { chat.loadCrash = nil }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if chat.technicalDetails, chat.activity == .generating, let tps = chat.liveTokPerSec {
                Text("\(Receipt.rate(tps)) tok/s")
                    .font(BrandFont.mono)
                    .monospacedDigit()
                    .foregroundStyle(theme.accentSecondary)
                    .accessibilityLabel("\(Receipt.rate(tps)) tokens per second")
            }
            Button {
                showingTones = true
            } label: {
                Label("Answer Style", systemImage: chat.deepResearch ? "flask.fill" : "text.bubble")
            }
            Button {
                model.newChat()
            } label: {
                Label("New Chat", systemImage: "square.and.pencil")
            }
            .disabled(chat.isAnswering)
        }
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

/// A thin strip under the navigation bar: Deep Research on, the model loading, a load crash.
private struct StatusStrip: View {
    let symbol: String?
    let text: LocalizedStringKey
    let tint: Color
    let onClose: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            if let symbol {
                Image(systemName: symbol).accessibilityHidden(true)
            } else {
                ProgressView().controlSize(.small)
            }
            Text(text)
                .font(BrandFont.captionMedium)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Dismiss")
            }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(tint.opacity(0.12))
        .background(.bar)
    }
}

/// Toast.tsx: a short message under the navigation bar, gone after 1.8 s.
private struct ToastView: View {
    @Binding var message: String?

    var body: some View {
        if let message {
            Text(message)
                .font(BrandFont.captionSemibold)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: message) {
                    AccessibilityNotification.Announcement(message).post()
                    try? await Task.sleep(for: .seconds(1.8))
                    withAnimation { self.message = nil }
                }
        }
    }
}
