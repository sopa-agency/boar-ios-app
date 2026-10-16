import BoarModels
import SwiftUI

/// The model catalog (android ModelsScreen.kt / ModelCatalogScreen.tsx): where more models come from (Hugging Face),
/// Apple's on-device model, then the answer models with their RAM fit, download, use and remove. Knowledge packs live on
/// the Documents screen; the embedding model is BOAR's own search engine, listed in Settings.
struct ModelsScreen: View {
    let controller: ModelsController

    var body: some View {
        List {
            Section {
                NavigationLink {
                    BrowseScreen(controller: controller)
                } label: {
                    Label {
                        VStack(alignment: .leading) {
                            Text("Discover GGUF Models")
                            Text("Browse Hugging Face models")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "sparkle.magnifyingglass")
                    }
                }
            }

            Section("Built into iOS") {
                AppleModelRow(controller: controller)
            }

            Section {
                ForEach(controller.answerModels) { asset in
                    CatalogRow(asset: asset, controller: controller)
                }
            } header: {
                Text("Answer Models")
            } footer: {
                Text("Verified local offline weights. Models run on this iPhone; one is loaded at a time.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(AppScreen.models.title)
        .onAppear(perform: controller.refresh)
        .modelsToast(controller)
    }
}
