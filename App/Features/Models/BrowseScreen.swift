import BoarModels
import SwiftUI

/// Hugging Face models on a page of their own (android BrowseScreen.kt): a search with size and sort filters, results
/// that page in as the list ends, and a repo's whole GGUF files to add. Only text-generation GGUF repos BOAR can run are
/// listed. The network is used only while this page is open.
struct BrowseScreen: View {
    @Environment(AppModel.self) private var model
    @Bindable var controller: ModelsController

    private var noResults: Bool {
        !controller.hfSearching && controller.hfError == nil && controller.hfSearched && controller.hfResults.isEmpty && controller.hfNext == nil
    }

    var body: some View {
        List {
            Section {
                Picker("Size", selection: $controller.hfSizeChoice) {
                    ForEach(HfQuery.Size.allCases, id: \.self) { size in
                        Text(verbatim: Self.label(size)).tag(size)
                    }
                }
                Picker("Sort", selection: $controller.hfSortChoice) {
                    Text("Trending").tag(HfQuery.Sort.trending)
                    Text("Most Downloaded").tag(HfQuery.Sort.downloads)
                    Text("Most Liked").tag(HfQuery.Sort.likes)
                    Text("Newest").tag(HfQuery.Sort.newest)
                }
            } footer: {
                VStack(alignment: .leading) {
                    Text("Text models in GGUF, one file under 12 GB, that this app can run. Not vetted by BOAR: check the RAM fit and the licence on the model's page.")
                    if !model.connectivity.online {
                        Text("You're offline. Connect to the internet to search Hugging Face; everything else works offline.")
                            .foregroundStyle(.orange)
                    }
                    if let added = controller.hfAdded {
                        Text("\(added) was added to Models. Download it from there.")
                            .foregroundStyle(.tint)
                    }
                }
            }

            if let error = controller.hfError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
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
                    ProgressView(controller.hfResults.isEmpty ? "Searching…" : "Loading more…")
                        .frame(maxWidth: .infinity)
                } else if controller.hfNext != nil {
                    Button("Load More", action: controller.hfMore)
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if noResults {
                ContentUnavailableView.search
            }
        }
        .navigationTitle("Discover Models")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $controller.hfQuery, prompt: Text("e.g. llama 3.2 3b instruct"))
        .onSubmit(of: .search, browse)
        // Opening the page lists what's trending in the default bucket, without typing anything.
        .task { if !controller.hfSearched { controller.hfBrowse() } }
    }

    private func browse() {
        controller.hfBrowse()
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
