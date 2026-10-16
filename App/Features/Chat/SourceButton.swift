import SwiftUI

/// One numbered source: its footnote number, title and match, opening the passage in a sheet.
struct SourceButton: View {
    let source: ChatSource
    let onOpen: (ChatSource) -> Void

    private var symbol: String { source.number <= 50 ? "\(source.number).circle" : "number.circle" }

    var body: some View {
        Button(action: open) {
            LabeledContent {
                if let sim = source.similarity {
                    Text(sim, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                }
            } label: {
                Label {
                    Text(source.title).lineLimit(1)
                } icon: {
                    Image(systemName: symbol)
                }
            }
        }
        .buttonStyle(.borderless)
        .font(.footnote)
        .accessibilityLabel(Text("Source \(source.number): \(source.title)"))
        .accessibilityHint(Text("Shows the passage BOAR read"))
    }

    private func open() {
        onOpen(source)
    }
}
