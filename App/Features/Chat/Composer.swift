import SwiftUI

/// The input bar, one glass pill like Messages: the answer style on the left, the question field, and one trailing
/// button that is the mic (empty field, voice input on), send (there is text) or stop (while answering).
struct Composer: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    /// The current answer style's symbol; Deep Research shows its own.
    let toneSymbol: String
    let toneLabel: String
    let deepResearch: Bool
    let answering: Bool
    let stopping: Bool
    let onSend: () -> Void
    let onStop: () -> Void
    let onTones: () -> Void
    /// On-device dictation; nil when voice input is off in Settings or this iPhone has no transcriber.
    var voice: VoiceInputController? = nil

    private var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The mic takes the trailing slot while dictating, or when there is nothing to send yet.
    private var showsMic: Bool {
        guard let voice, !answering else { return false }
        return voice.active || !hasText
    }

    var body: some View {
        HStack(alignment: .bottom) {
            Button("Answer Style", systemImage: deepResearch ? "flask.fill" : toneSymbol, action: onTones)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .frame(minHeight: 36)
                .accessibilityValue(deepResearch ? Text("\(toneLabel), Deep Research on") : Text(toneLabel))
                .accessibilityHint("Choose how BOAR answers")

            TextField(deepResearch ? "Ask with Deep Research" : "Ask BOAR", text: $text, axis: .vertical)
                .lineLimit(1...5)
                .focused(focused)
                .submitLabel(.send)
                .onSubmit(submit)
                .frame(minHeight: 36)

            trailing
        }
        .font(.body)
        .padding(.leading)
        .padding(4)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        .padding(.horizontal)
    }

    @ViewBuilder private var trailing: some View {
        if showsMic, let voice {
            VoiceButton(voice: voice, text: $text)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .frame(minWidth: 36, minHeight: 36)
        } else {
            Button(action: answering ? onStop : send) {
                Label(answering ? "Stop Answering" : "Send", systemImage: answering ? Symbols.stop : Symbols.send)
                    .labelStyle(.iconOnly)
                    .fontWeight(.semibold)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .disabled(!answering && !hasText)
            .accessibilityLabel(answering ? (stopping ? Text("Stopping") : Text("Stop Answering")) : Text("Send"))
        }
    }

    private func submit() {
        if hasText && !answering { send() }
    }

    private func send() {
        voice?.cancel()
        onSend()
    }
}
