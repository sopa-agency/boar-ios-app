import SwiftUI

/// One status line: a symbol (or a spinner), the text, and an optional dismiss button.
struct ChatBanner: View {
    let symbol: String?
    let text: LocalizedStringKey
    let onClose: (() -> Void)?

    var body: some View {
        HStack {
            if let symbol {
                Image(systemName: symbol).accessibilityHidden(true)
            } else {
                ProgressView()
            }
            Text(text)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onClose {
                Button("Dismiss", systemImage: "xmark", action: onClose)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.horizontal)
    }
}
