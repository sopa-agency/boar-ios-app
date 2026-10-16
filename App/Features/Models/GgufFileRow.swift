import BoarModels
import SwiftUI

/// One GGUF file in an open repo: its name, size and fit on this iPhone, the recommended badge, and an Add button.
struct GgufFileRow: View {
    let file: HfBrowser.GgufFile
    let recommended: Bool
    let ramBytes: Int64
    let onAdd: () -> Void

    private var name: String { file.filename.replacing(/\.gguf$/.ignoresCase(), with: "") }
    private var fit: Compatibility { Compatibility.compute(sizeBytes: file.sizeBytes, deviceRamBytes: ramBytes) }

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(verbatim: name)
                    .font(.subheadline)
                HStack {
                    Text(file.sizeBytes, format: .byteCount(style: .file))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if recommended {
                        Text("\(Image(systemName: Symbols.recommended)) Recommended")
                            .fontWeight(.semibold)
                            .foregroundStyle(.tint)
                    }
                }
                .font(.footnote)
                CompatibilityLabel(fit: fit)
            }
            Spacer()
            Button("Add \(name)", systemImage: "plus.circle", action: onAdd)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .font(.title2)
                .disabled(fit == .red)
        }
    }
}
