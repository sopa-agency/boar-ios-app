import SwiftUI

/// Step 3: the knowledge package, recommended by free space.
struct KnowledgeStep: View {
    let flow: SetupFlow

    private var plan: PackagePlan? { flow.plans.first { $0.package == flow.package } }
    private var bytes: Int64 { plan?.downloadBytes ?? 0 }

    var body: some View {
        List {
            Section {
                ForEach(flow.plans) { p in
                    PackageRow(plan: p, flow: flow)
                }
            } footer: {
                Text("Everything downloads once, together with the answer model. Then BOAR works offline.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Knowledge")
        .safeAreaInset(edge: .bottom) {
            SetupBottomButton(title: bytes > 0 ? "Download \(FeatureFormat.megabytes(bytes))" : "Continue",
                              enabled: (plan?.shortfallBytes ?? 0) == 0, action: install)
        }
    }

    private func install() {
        withAnimation { flow.install() }
    }
}
