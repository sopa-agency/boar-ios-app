import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

struct SettingsKnowledgeSection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices
    @State private var collections = 0

    var body: some View {
        let packs = services.catalog.corpusCatalog.filter(services.isPresent)
        Section {
            Text(packs.isEmpty ? String(localized: "No knowledge packs yet: the built-in library only.")
                 : String(localized: "Knowledge packs on this iPhone: \(packs.map(\.shortName).joined(separator: ", "))"))
                .font(.footnote)
            LabeledContent("Your Documents", value: String(localized: "\(collections) collections"))
            Button("Open Documents and Packs", systemImage: AppScreen.documents.symbol) { model.selection = .screen(.documents) }
        } header: {
            Text("Offline Knowledge Base")
        }
        .task { collections = (try? await services.background { try $0.knowledgeBase.collections().count }) ?? 0 }
    }
}
