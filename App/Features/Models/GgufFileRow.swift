import BoarModels
import SwiftUI

/// One GGUF file in an open repo, with its size and an Add button.
struct GgufFileRow: View {
    let file: HfBrowser.GgufFile
    let recommended: Bool
    let onAdd: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(verbatim: file.filename)
                    .font(.subheadline)
                HStack(spacing: 4) {
                    Text(verbatim: FeatureFormat.megabytes(file.sizeBytes))
                    if recommended {
                        Text("· Recommended").foregroundStyle(.tint)
                    }
                    if file.sha256 == nil {
                        Text("· No checksum available")
                    }
                }
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Add \(file.filename)", systemImage: "plus.circle", action: onAdd)
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
        }
    }
}
