import BoarModels
import SwiftUI

/// Knowledge's two chip rows over the pack list (android KnowledgePacks, adam, Dec 7): the language, All / PT / EN, one at a
/// time (the first filter, All by default); then the topics after it, several at once, with a leading All chip that is on when
/// none is picked. A topic the language left empty drops out.
struct PackFilters: View {
    @Bindable var controller: ModelsController

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            chips("Language") {
                ForEach(PackLanguage.Filter.allCases, id: \.self) { f in
                    EvalChip(title: Text(verbatim: title(f)), on: controller.packLanguage == f) { controller.packLanguage = f }
                }
            }
            chips("Topic") {
                EvalChip(title: Text("All"), on: controller.shownPackTopics.isEmpty) { controller.togglePackTopic(nil) }
                ForEach(controller.packTopicKeys, id: \.self) { key in
                    EvalChip(title: Text(verbatim: controller.packTopicTitle(key)), on: controller.shownPackTopics.contains(key)) {
                        controller.togglePackTopic(key)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func title(_ f: PackLanguage.Filter) -> String {
        switch f {
        case .all: String(localized: "All")
        case .pt: "PT"
        case .en: "EN"
        }
    }

    private func chips<Content: View>(_ label: LocalizedStringKey, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.boar("ui.caption").weight(.semibold))
                .foregroundStyle(.boar(.secondary))
            FlowChips(spacing: 6) { content() }
        }
    }
}
