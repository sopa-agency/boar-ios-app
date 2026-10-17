import BoarModels
import SwiftUI

/// Hugging Face models on a page of their own (android BrowseScreen.kt): a search with size and sort filters, results
/// that page in as the list ends, and a repo's GGUF files to add. Only text-generation GGUF repos BOAR can run are
/// listed. The network is used only while this page is open.
struct BrowseScreen: View {
    @Environment(AppModel.self) private var model
    @Bindable var controller: ModelsController

    private var noResults: Bool {
        !controller.hfSearching && controller.hfError == nil && controller.hfSearched && controller.hfResults.isEmpty && controller.hfNext == nil
    }

    var body: some View {
        List {
            if !model.connectivity.online {
                Section {
                    Label("You're offline. Connect to the internet to search for models.", systemImage: Symbols.offline)
                        .foregroundStyle(.orange)
                }
            }

            if let added = controller.hfAdded {
                Section {
                    Label("\(added) was added to Models. Download it from there.", systemImage: Symbols.active)
                        .foregroundStyle(.tint)
                }
            }

            if let error = controller.hfError {
                Section {
                    Label(error, systemImage: Symbols.error)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Picker("Size", selection: $controller.hfSizeChoice) {
                    ForEach(HfQuery.Size.allCases, id: \.self) { size in
                        Text(Self.label(size)).tag(size)
                    }
                }
                Picker("Sort", selection: $controller.hfSortChoice) {
                    Text("Trending").tag(HfQuery.Sort.trending)
                    Text("Most Downloaded").tag(HfQuery.Sort.downloads)
                    Text("Most Liked").tag(HfQuery.Sort.likes)
                    Text("Newest").tag(HfQuery.Sort.newest)
                }
            } footer: {
                Text("Bigger models can answer better but need more memory.")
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
            } header: {
                if !controller.hfResults.isEmpty { Text("Hugging Face") }
            } footer: {
                if !controller.hfResults.isEmpty {
                    Text("Not checked by BOAR. Look at the model's page for its license before you use it.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if noResults {
                ContentUnavailableView.search
            }
        }
        .navigationTitle("Find More Models")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $controller.hfQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search models"))
        .onSubmit(of: .search, browse)
        // Opening the page lists what's trending in the default bucket, without typing anything.
        .task { if !controller.hfSearched { controller.hfBrowse() } }
    }

    private func browse() {
        controller.hfBrowse()
    }

    private static func label(_ s: HfQuery.Size) -> LocalizedStringKey {
        switch s {
        case .any: "Any"
        case .under1B: "Tiny"
        case .b1_3: "Small"
        case .b3_6: "Medium"
        case .b6_9: "Large"
        case .b9_20: "Very Large"
        }
    }
}
