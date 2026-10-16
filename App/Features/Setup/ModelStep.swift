import BoarModels
import SwiftUI

/// Step 2: the answer model, recommended by this iPhone's memory.
struct ModelStep: View {
    let flow: SetupFlow

    private var compactRecommended: Bool {
        guard let rec = flow.recommendedId.flatMap({ id in flow.models.first { $0.id == id } }) else { return false }
        return flow.isCompact(rec)
    }

    var body: some View {
        List {
            Section {
                ForEach(flow.models) { m in
                    ModelChoiceRow(model: m, flow: flow)
                }
            } header: {
                Text("It writes the answers on this iPhone. You can change it later in Models.")
            } footer: {
                if compactRecommended {
                    Text("This iPhone has \(Units.formatBytes(flow.totalRamBytes)) of memory, so Fast is selected. You can still choose More accurate.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Choose the answer model")
        .safeAreaInset(edge: .bottom) {
            SetupBottomButton(title: "Continue", enabled: flow.chosenId != nil, action: next)
        }
    }

    private func next() {
        withAnimation { flow.next() }
    }
}
