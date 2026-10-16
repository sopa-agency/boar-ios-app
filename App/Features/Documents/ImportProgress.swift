import SwiftUI

/// The import's current stage, with cancel.
struct ImportProgress: View {
    let stage: DocumentsController.Stage
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            switch stage {
            case .reading:
                ProgressView("Reading files…")
            case .recognizing(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1))) { Text("Recognizing text on the pages…") }
            case .chunking:
                ProgressView("Splitting into chunks…")
            case .embedding(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1))) { Text("Indexing \(done) of \(total)…") }
            }
            Button("Cancel Import", role: .cancel, action: onCancel)
                .buttonStyle(.borderless)
        }
        .font(.subheadline)
    }
}
