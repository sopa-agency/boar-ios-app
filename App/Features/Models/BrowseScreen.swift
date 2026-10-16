import BoarModels
import SwiftUI

/// Hugging Face models on a page of their own (android BrowseScreen.kt): a search with size and sort filters, results
/// that page in as the list ends, and a repo's whole GGUF files to add. Only text-generation GGUF repos BOAR can run are
/// listed. The network is used only while this page is open.
struct BrowseScreen: View {
    @Environment(AppModel.self) private var model
    @Bindable var controller: ModelsController
    @Environment(\.boarTheme) private var theme

    var body: some View {
        List {
            Section {
                Picker("Size", selection: Binding(get: { controller.hfSize }, set: { controller.hfBrowse(size: $0) })) {
                    ForEach(HfQuery.Size.allCases, id: \.self) { size in
                        Text(verbatim: Self.label(size)).tag(size)
                    }
                }
                Picker("Sort", selection: Binding(get: { controller.hfSort }, set: { controller.hfBrowse(sort: $0) })) {
                    Text("Trending").tag(HfQuery.Sort.trending)
                    Text("Most Downloaded").tag(HfQuery.Sort.downloads)
                    Text("Most Liked").tag(HfQuery.Sort.likes)
                    Text("Newest").tag(HfQuery.Sort.newest)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Text models in GGUF, one file under 12 GB, that this app can run. Not vetted by BOAR: check the RAM fit and the licence on the model's page.")
                    if !model.connectivity.online {
                        Text("You're offline. Connect to the internet to search Hugging Face; everything else works offline.")
                            .foregroundStyle(theme.warning)
                    }
                    if let added = controller.hfAdded {
                        Text("\(added) was added to Models. Download it from there.")
                            .foregroundStyle(theme.accent)
                    }
                }
            }

            if let error = controller.hfError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(theme.danger)
                        .font(BrandFont.caption)
                }
            }

            Section {
                ForEach(controller.hfResults) { repo in
                    RepoRow(repo: repo, controller: controller)
                        .onAppear {
                            if repo.id == controller.hfResults.last?.id { controller.hfMore() }
                        }
                }
                if controller.hfSearching {
                    HStack {
                        Spacer()
                        ProgressView(controller.hfResults.isEmpty ? "Searching…" : "Loading more…")
                        Spacer()
                    }
                } else if controller.hfNext != nil {
                    Button("Load More") { controller.hfMore() }
                }
            }
        }
        .overlay {
            if !controller.hfSearching && controller.hfError == nil && controller.hfSearched && controller.hfResults.isEmpty && controller.hfNext == nil {
                ContentUnavailableView.search(text: controller.hfQuery)
            }
        }
        .navigationTitle("Discover Models")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $controller.hfQuery, prompt: Text("e.g. llama 3.2 3b instruct"))
        .onSubmit(of: .search) { controller.hfBrowse() }
        // Opening the page lists what's trending in the default bucket, without typing anything.
        .task { if !controller.hfSearched { controller.hfBrowse() } }
    }

    private static func label(_ s: HfQuery.Size) -> String {
        switch s {
        case .any: "≤20B"
        case .under1B: "<1B"
        case .b1_3: "1–3B"
        case .b3_6: "3–6B"
        case .b6_9: "6–9B"
        case .b9_20: "9–20B"
        }
    }
}

private struct RepoRow: View {
    let repo: HfBrowser.Repo
    let controller: ModelsController
    @Environment(\.boarTheme) private var theme

    private var open: Bool { controller.hfOpenRepo == repo.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Only the header opens and closes the repo; a file's Add button doesn't collapse it.
            Button {
                withAnimation(.snappy) { controller.hfOpen(repo.id) }
            } label: {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: repo.id)
                            .font(BrandFont.bodyMedium)
                            .foregroundStyle(.primary)
                        let facts = [repo.params.map(HfQuery.formatParams), repo.architecture].compactMap { $0 }
                        if !facts.isEmpty {
                            Text(verbatim: facts.joined(separator: " · "))
                                .font(BrandFont.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("\(repo.downloads ?? 0) downloads · \(repo.likes ?? 0) likes · Not vetted by BOAR")
                            .font(BrandFont.monoSmall)
                            .foregroundStyle(.tertiary)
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
                        .font(BrandFont.caption)
                        .foregroundStyle(.secondary)
                }
                let recommended = HfQuery.recommended(controller.hfFiles.map(\.filename))
                ForEach(controller.hfFiles) { file in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: file.filename)
                                .font(BrandFont.caption)
                            HStack(spacing: 4) {
                                Text(verbatim: FeatureFormat.megabytes(file.sizeBytes))
                                if file.filename == recommended {
                                    Text("· Recommended").foregroundStyle(theme.accent)
                                }
                                if file.sha256 == nil {
                                    Text("· No checksum available")
                                }
                            }
                            .font(BrandFont.monoSmall)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Add", systemImage: "plus.circle") { controller.hfAdd(repo.id, file) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .accessibilityLabel("Add \(file.filename)")
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}
