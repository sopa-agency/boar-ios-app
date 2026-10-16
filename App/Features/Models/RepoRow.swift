import BoarModels
import SwiftUI

/// A Hugging Face repo in the results; opening it lists its GGUF files to add.
struct RepoRow: View {
    let repo: HfBrowser.Repo
    let controller: ModelsController

    private var open: Bool { controller.hfOpenRepo == repo.id }
    private var facts: [String] { [repo.params.map(HfQuery.formatParams), repo.architecture].compactMap { $0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Only the header opens and closes the repo; a file's Add button doesn't collapse it.
            Button(action: toggle) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading) {
                        Text(verbatim: repo.id)
                            .foregroundStyle(.primary)
                        if !facts.isEmpty {
                            Text(verbatim: facts.joined(separator: " · "))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Text("\(repo.downloads ?? 0) downloads · \(repo.likes ?? 0) likes · Not vetted by BOAR")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Hides the files" : "Shows the GGUF files")

            if open {
                if controller.hfBusy {
                    ProgressView()
                } else if controller.hfFiles.isEmpty {
                    Text("No .gguf files found in this repo.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                let recommended = HfQuery.recommended(controller.hfFiles.map(\.filename))
                ForEach(controller.hfFiles) { file in
                    GgufFileRow(file: file, recommended: file.filename == recommended) {
                        controller.hfAdd(repo.id, file)
                    }
                }
            }
        }
    }

    private func toggle() {
        withAnimation(.snappy) { controller.hfOpen(repo.id) }
    }
}
