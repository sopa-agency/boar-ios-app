import BoarRAG
import SwiftUI

/// One imported collection: on/off for search, its counts, and export.
struct CollectionRow: View {
    let collection: KnowledgeBase.Collection
    @Bindable var documents: DocumentsController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $documents[activeFor: collection.id]) {
                Text(verbatim: collection.name)
                    .font(.headline)
                Text("\(collection.docCount) docs · \(collection.chunkCount) chunks")
                    .monospacedDigit()
                if let file = collection.sourceFilename {
                    Text(verbatim: file)
                        .lineLimit(1)
                }
            }
            .accessibilityHint("When off, answers don't search this collection")
            ShareLink(item: documents.exportFile(collection), preview: SharePreview(collection.name)) {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderless)
            .font(.subheadline)
        }
    }
}
