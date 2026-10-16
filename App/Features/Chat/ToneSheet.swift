import BoarAnswer
import SwiftUI

/// The style sheet (android ToneSheet): every answer style with what it does, the current one checked, and Deep
/// Research below (it runs in any style).
struct ToneSheet: View {
    @Bindable var chat: ChatController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("How BOAR answers") {
                    ForEach(chat.tones, id: \.id) { tone in
                        ToneRow(tone: tone, selected: tone.id == chat.personalityId, onSelect: select)
                    }
                }
                Section {
                    Toggle(isOn: $chat.deepResearchEnabled) {
                        Label("Deep Research", systemImage: "flask")
                    }
                } footer: {
                    Text("Breaks your question into sub-questions, researches each one, then writes one answer. Several model calls in a row: noticeably slower. Works with any style above.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Answer Style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark", action: close)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func select(_ id: String) {
        chat.setTone(id)
        dismiss()
    }

    private func close() {
        dismiss()
    }
}
