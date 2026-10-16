import SwiftUI

/// The input bar (styles.inputContainer): the answer style, the question field, on-device dictation (when voice input
/// is on), and send or stop.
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

    private var canSend: Bool { !answering && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .bottom) {
            Button(action: onTones) {
                Text(toneIcon)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .accessibilityLabel("Answer style")
            .accessibilityHint("Choose how BOAR answers, and Deep Research")

            HStack(alignment: .bottom) {
                TextField("Research question…", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .focused(focused)
                    .submitLabel(.send)
                    .onSubmit(submit)
                    .padding(.vertical, 6)

                if let voice, !answering {
                    VoiceButton(voice: voice, text: $text)
                }

                if answering {
                    Button(stopping ? "Stopping" : "Stop", systemImage: "stop.circle.fill", action: onStop)
                        .foregroundStyle(.red)
                        .symbolEffect(.pulse, isActive: stopping)
                } else {
                    Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                        .disabled(!canSend)
                }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .buttonStyle(.borderless)
            .padding(.leading)
            .padding(.trailing, 6)
            .padding(.vertical, 4)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private func submit() {
        if canSend { onSend() }
    }

    private func send() {
        voice?.cancel()
        onSend()
    }
}
