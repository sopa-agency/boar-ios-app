import SwiftUI

/// Under a finished answer: helpful / unhelpful, the receipt, the reasoning toggle, copy and share.
struct AnswerFooter: View {
    let message: ChatItem
    let chat: ChatController
    let shown: String
    let hasReasoning: Bool
    @Binding var showReasoning: Bool

    var body: some View {
        HStack(spacing: 16) {
            Button(message.feedback == "up" ? "Rated helpful" : "Helpful",
                   systemImage: message.feedback == "up" ? "hand.thumbsup.fill" : "hand.thumbsup", action: rateUp)
            Button(message.feedback == "down" ? "Rated unhelpful" : "Unhelpful",
                   systemImage: message.feedback == "down" ? "hand.thumbsdown.fill" : "hand.thumbsdown", action: rateDown)
            Spacer(minLength: 4)
            if let receipt = message.receipt {
                ReceiptButton(receipt: receipt)
                    .labelStyle(.titleOnly)
            }
            if hasReasoning {
                Button(showReasoning ? "Hide reasoning" : "Show reasoning",
                       systemImage: showReasoning ? "brain.fill" : "brain", action: toggleReasoning)
            }
            Button("Copy answer", systemImage: "doc.on.doc", action: copy)
            ShareLink(item: shown) {
                Label("Share answer", systemImage: "square.and.arrow.up")
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    private func rateUp() {
        chat.rate(message.id, "up")
    }

    private func rateDown() {
        chat.rate(message.id, "down")
    }

    private func toggleReasoning() {
        showReasoning.toggle()
    }

    private func copy() {
        UIPasteboard.general.string = shown
    }
}
