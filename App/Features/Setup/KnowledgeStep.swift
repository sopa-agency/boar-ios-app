import BoarModels
import SwiftUI

/// Step 3: the knowledge package, recommended by free space. Encyclopedia waits under More Options unless it is the
/// recommendation or the choice.
struct KnowledgeStep: View {
    let flow: SetupFlow
    @State private var showMore = false

    private func isMore(_ p: PackagePlan) -> Bool {
        SetupModel.moreOptionsTierIds.contains(p.package.tierId) && flow.recommendedPackage != p.package
    }
    private var main: [PackagePlan] { flow.plans.filter { !isMore($0) } }
    private var more: [PackagePlan] { flow.plans.filter(isMore) }

    private var plan: PackagePlan? { flow.plans.first { $0.package == flow.package } }
    private var bytes: Int64 { plan?.downloadBytes ?? 0 }

    var body: some View {
        List {
            SetupHeader(title: "Library",
                        message: "What BOAR can read to answer you. It downloads once, together with the answer model; then BOAR works offline.")
            Section {
                ForEach(main) { p in
                    PackageRow(plan: p, flow: flow)
                }
            } footer: {
                Text("Sizes are the whole download, answer model included.")
            }
            if !more.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showMore) {
                        ForEach(more) { p in
                            PackageRow(plan: p, flow: flow)
                        }
                    } label: {
                        Text("More Options")
                    }
                }
            }
        }
        .groupedListStyle()
        .readableWidth()
        // The header is the first row: no extra list margin between it and the navigation bar.
        .contentMargins(.top, 0, for: .scrollContent)
        .onAppear {
            // A package chosen earlier from More Options stays in view.
            if more.contains(where: { $0.package == flow.package }) { showMore = true }
        }
        .safeAreaInset(edge: .bottom) {
            SetupBottomButton(title: bytes > 0 ? "Download \(FeatureFormat.megabytes(bytes))" : "Continue",
                              enabled: (plan?.shortfallBytes ?? 0) == 0, action: install)
        }
    }

    private func install() {
        withAnimation { flow.install() }
    }
}
