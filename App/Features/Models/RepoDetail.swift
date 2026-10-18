#if os(macOS)
import BoarModels
import SwiftUI

/// A Hugging Face model beside the results (Mac): who made it, how popular and how big it is, its page, and the GGUF
/// files BOAR can run, each with its fit on this Mac and an Add button.
struct RepoDetail: View {
    let repo: HfBrowser.Repo?
    let controller: ModelsController

    var body: some View {
        if let repo {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: RepoDetail.name(repo.id))
                            .font(.title2.bold())
                        Text(verbatim: repo.id.split(separator: "/").first.map(String.init) ?? "")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    if let downloads = repo.downloads {
                        LabeledContent("Downloads", value: downloads.formatted(.number.notation(.compactName)))
                    }
                    if let likes = repo.likes {
                        LabeledContent("Likes", value: likes.formatted(.number.notation(.compactName)))
                    }
                    if let params = repo.params, params > 0 {
                        LabeledContent("Parameters", value: params.formatted(.number.notation(.compactName)))
                    }
                    if let arch = repo.architecture, !arch.isEmpty {
                        LabeledContent("Architecture", value: arch)
                    }
                    if let context = repo.contextLength, context > 0 {
                        LabeledContent("Context", value: String(localized: "\(context.formatted()) tokens"))
                    }
                    if let url = URL(string: "https://huggingface.co/\(repo.id)") {
                        Link(destination: url) {
                            Label("Model Page", systemImage: "safari")
                        }
                    }
                } footer: {
                    Text("Not checked by BOAR. Look at the model's page for its license before you use it.")
                }

                Section {
                    if controller.hfBusy {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if controller.hfFiles.isEmpty {
                        Text("No files BOAR can use in this model.")
                            .foregroundStyle(.secondary)
                    }
                    let recommended = HfQuery.recommended(controller.hfFiles.map(\.filename))
                    ForEach(controller.hfFiles) { file in
                        GgufFileRow(file: file, recommended: file.filename == recommended, ramBytes: controller.totalRamBytes) {
                            controller.hfAdd(repo.id, file)
                        }
                    }
                } header: {
                    Text("Files")
                } footer: {
                    Text("Add puts the file in Models, where you download it.")
                }
            }
        } else {
            ContentUnavailableView("Select a Model", systemImage: "square.stack.3d.up",
                                   description: Text("Its files, sizes and fit on this \(Platform.deviceNoun) appear here."))
        }
    }

    /// "Llama-3.2-3B-Instruct" for "bartowski/Llama-3.2-3B-Instruct-GGUF".
    static func name(_ id: String) -> String {
        let last = id.split(separator: "/").last.map(String.init) ?? id
        return last.replacing(/[-_.]gguf$/.ignoresCase(), with: "")
    }
}
#endif
