import BoarModels
import SwiftUI

/// Step 3: the knowledge package, recommended by free space.
struct KnowledgeStep: View {
    let flow: SetupFlow

    private var plan: PackagePlan? { flow.plans.first { $0.package == flow.package } }
    private var bytes: Int64 { plan?.downloadBytes ?? 0 }
    /// The one total: the package and its topics, packs only. "Continue" when all of it is on the phone.
    private var title: LocalizedStringKey {
        bytes > 0 ? "Download \(Units.formatBytesFine(flow.chosenPacksBytes))" : "Continue"
    }

    var body: some View {
        List {
            SetupHeader(title: "Library",
                        message: "What BOAR can read to answer you. It downloads once, together with the answer model; then BOAR works offline.")
            Section {
                ForEach(flow.plans) { p in
                    PackageRow(plan: p, flow: flow)
                }
                .boarRowBackground()
            }
            if !flow.topics.isEmpty {
                TopicPills(flow: flow)
            }
        }
        .groupedListStyle()
        .boarListBackground()
        .readableWidth()
        // The header is the first row: no extra list margin between it and the navigation bar.
        .contentMargins(.top, 0, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            SetupBottomButton(title: title,
                              enabled: (plan?.shortfallBytes ?? 0) == 0, action: install)
        }
    }

    private func install() {
        withAnimation { flow.install() }
    }
}

/// Topic packs as pills, title only, in the setup language (android TopicPills): pick any; they download with the package, and
/// the install button's size counts them.
private struct TopicPills: View {
    let flow: SetupFlow
    @Environment(\.palette) private var palette

    var body: some View {
        Section {
            FlowChips {
                ForEach(flow.topics) { a in
                    let on = flow.topicIds.contains(a.id)
                    Button { flow.toggleTopic(a.id) } label: {
                        Text(verbatim: PackTopic.shortTitle(a.packLabel))
                            .boarText("ui.body")
                            .foregroundStyle(Color(on ? palette.textInverse : palette.textPrimary))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color(on ? palette.emerald600 : palette.bgCard), in: .capsule)
                            .overlay(Capsule().strokeBorder(Color(on ? palette.emerald600 : palette.borderDefault)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .padding(.vertical, 4)
        } header: {
            Text("Add topics")
        } footer: {
            Text("Pick what interests you. Each one downloads with the package, and you can change them later in Knowledge.")
        }
    }
}
