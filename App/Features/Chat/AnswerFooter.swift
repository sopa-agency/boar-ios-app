import SwiftUI

/// Under a finished answer: copy, helpful / not helpful, share, and More (Ask Again; Performance Details with technical
/// details on). At large text sizes copy and share move into More.
struct AnswerFooter: View {
    let message: ChatItem
    let chat: ChatController
    let shown: String
    @State private var showingReceipt = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                copyButton
                ratingButtons
                shareButton
                Spacer(minLength: 0)
                if chat.technicalDetails, let receipt = message.receipt {
                    ReceiptButton(receipt: receipt, action: showReceipt)
                }
                moreMenu(compact: false)
            }
            HStack {
                ratingButtons
                Spacer(minLength: 0)
                moreMenu(compact: true)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .sheet(isPresented: $showingReceipt) {
            if let receipt = message.receipt { ReceiptDetails(receipt: receipt) }
        }
        .debugReceipt($showingReceipt)
    }

    private var copyButton: some View {
        Button("Copy", systemImage: "doc.on.doc", action: copy)
    }

    private var shareButton: some View {
        ShareLink(item: shown) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
    }

    @ViewBuilder private var ratingButtons: some View {
        Button(message.feedback == "up" ? "Rated Helpful" : "Helpful",
               systemImage: message.feedback == "up" ? "hand.thumbsup.fill" : "hand.thumbsup", action: rateUp)
        Button(message.feedback == "down" ? "Rated Not Helpful" : "Not Helpful",
               systemImage: message.feedback == "down" ? "hand.thumbsdown.fill" : "hand.thumbsdown", action: rateDown)
    }

    private func moreMenu(compact: Bool) -> some View {
        Menu("More", systemImage: "ellipsis") {
            if compact {
                copyButton
                shareButton
            }
            Button("Ask Again", systemImage: Symbols.retry, action: askAgain)
                .disabled(chat.isAnswering)
            if chat.technicalDetails, message.receipt != nil {
                Button("Performance Details", systemImage: Symbols.performance, action: showReceipt)
            }
        }
        .labelStyle(.iconOnly)
    }

    private func rateUp() {
        chat.rate(message.id, "up")
    }

    private func rateDown() {
        chat.rate(message.id, "down")
    }

    private func askAgain() {
        if let q = chat.question(for: message.id) { chat.send(q) }
    }

    private func showReceipt() {
        showingReceipt = true
    }

    private func copy() {
        UIPasteboard.general.string = shown
    }
}
