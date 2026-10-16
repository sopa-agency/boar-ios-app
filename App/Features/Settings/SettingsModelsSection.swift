import BoarAnswer
import BoarAppleAI
import BoarCore
import BoarModels
import SwiftUI

struct SettingsModelsSection: View {
    @Environment(AppModel.self) private var model
    let services: BoarServices

    var body: some View {
        @Bindable var model = model
        let installed = services.installed(.llm)
        Section {
            LabeledContent("Answering With", value: model.chat?.modelLabel ?? "—")
            Picker("Answer Engine", selection: $model.backendChoice) {
                Text("Downloaded Model (llama.cpp)").tag(ModelBackend.llama)
                Text("Apple On-Device Model").tag(ModelBackend.apple)
                    .selectionDisabled(!model.appleModelAvailability.isAvailable)
            }
            LabeledContent("Installed Models", value: installed.isEmpty ? "—" : installed.map(\.shortName).joined(separator: ", "))
            if let emb = services.catalog.models.first(where: { $0.kind == .embedding }) {
                if services.isPresent(emb) {
                    Label("Search model: \(emb.shortName)", systemImage: "checkmark.circle")
                        .font(.footnote)
                } else {
                    Label("Search model \(emb.shortName) isn't on this iPhone. Run setup again from Recovery.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            Button("Open the Model Catalog", systemImage: AppScreen.models.symbol) { model.selection = .screen(.models) }
        } header: {
            Text("Models")
        } footer: {
            if !model.appleModelAvailability.isAvailable {
                Text(model.appleModelAvailability.userMessage)
            }
        }
    }
}
