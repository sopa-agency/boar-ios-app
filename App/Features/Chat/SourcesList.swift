import SwiftUI

/// The numbered sources under an answer (components/SourceFootnotes.tsx); each opens the passage the model read.
struct SourcesList: View {
    let sources: [ChatSource]
    let onOpen: (ChatSource) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Retrieved sources")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ForEach(sources) { source in
                SourceButton(source: source, onOpen: onOpen)
            }
        }
    }
}
