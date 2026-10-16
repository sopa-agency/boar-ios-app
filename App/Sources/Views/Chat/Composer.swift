import SwiftUI

/// The input bar (styles.inputContainer): the answer style on the left, the question field, the on-device dictation
/// button (when voice input is on), send or stop.
struct Composer: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    let toneIcon: String
    let answering: Bool
    let stopping: Bool
    let onSend: () -> Void
    let onStop: () -> Void
    let onTones: () -> Void
    /// On-device dictation; nil when voice input is off in Settings or this iPhone has no transcriber.
    var voice: VoiceInputController? = nil
    @Environment(\.boarTheme) private var theme

    private var canSend: Bool { !answering && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                Button(action: onTones) {
                    Text(toneIcon)
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Answer style")
                .accessibilityHint("Choose how BOAR answers, and Deep Research")

                TextField("Research question…", text: $text, axis: .vertical)
                    .font(BrandFont.body)
                    .lineLimit(1...5)
                    .focused(focused)
                    .submitLabel(.send)
                    .onSubmit { if canSend { onSend() } }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))

                if let voice, !answering {
                    VoiceButton(voice: voice, text: $text)
                }

                if answering {
                    Button(action: onStop) {
                        Image(systemName: "stop.fill")
                            .font(.body.weight(.bold))
                            .frame(width: 44, height: 44)
                            .symbolEffect(.pulse, isActive: stopping)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .glassEffect(.regular.tint(theme.danger).interactive(), in: .circle)
                    .accessibilityLabel(stopping ? "Stopping" : "Stop")
                } else {
                    Button {
                        voice?.cancel()
                        onSend()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.body.weight(.bold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(canSend ? .white : .secondary)
                    .glassEffect(canSend ? .regular.tint(theme.accent).interactive() : .regular, in: .circle)
                    .disabled(!canSend)
                    .accessibilityLabel("Send")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }
}

/// The mic: starts on-device dictation into the field, stops it; live partial text appears as it's heard.
private struct VoiceButton: View {
    let voice: VoiceInputController
    @Binding var text: String
    @Environment(\.boarTheme) private var theme

    private var listening: Bool { voice.state == .listening }

    var body: some View {
        Button {
            if voice.active { voice.stop() } else { voice.start(prefix: text) { text = $0 } }
        } label: {
            Group {
                switch voice.state {
                case .idle: Image(systemName: "mic")
                case .preparing, .finishing: ProgressView().controlSize(.small)
                case .installing(let p): ProgressView(value: p).progressViewStyle(.circular).controlSize(.small)
                case .listening: Image(systemName: "waveform").symbolEffect(.variableColor.iterative, isActive: true)
                }
            }
            .font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(listening ? .white : .primary)
        .glassEffect(listening ? .regular.tint(theme.accent).interactive() : .regular.interactive(), in: .circle)
        .accessibilityLabel(voice.active ? Text("Stop dictation") : Text("Dictate"))
        .accessibilityHint(voice.active ? Text("Keeps the words heard so far") : Text("Speak your question; it's transcribed on this iPhone"))
        .alert("Dictation", isPresented: Binding(get: { voice.error != nil }, set: { if !$0 { voice.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(voice.error ?? "")
        }
    }
}
