import SwiftUI

/// The chat header icon's sheet (android `LabHooks.HeaderBadges`): the last three plugins used among those on, newest
/// first, each opening its page; and Manage plugins, the list with every switch. The rest of the plugins are one tap away
/// there. No Off list since Nov 28 (adam: "show cohazard as off, lets remove that, dont need", 8b1fbe30); the icon's
/// own rules (`Labs.headerIconShown`) still count the plugins switched off from their pages.
///
/// A tap on a plugin closes the sheet and opens its page over the chat with Done, as Android closes the sheet and
/// navigates to the page (`go("lab:id")`).
struct PluginsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var labs = Labs.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(labs.recentShown, id: \.id) { lab in
                        Button { model.openPluginFromList(lab.id) } label: {
                            SheetRow(lab: lab, trailing: count(lab))
                        }
                        .listRowButton()
                    }
                } header: {
                    Text("RECENT PLUGINS")
                }
                // The list with every switch, in every profile (t9 1725).
                Section {
                    Button {
                        dismiss()
                        model.selection = .screen(.labs)
                    } label: {
                        Text("Manage plugins ›")
                            .font(.boar("ui.body").weight(.bold))
                            .foregroundStyle(.boar(.success))
                    }
                }
            }
            .navigationTitle("Plugins")
            .inlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 360)
        #endif
    }

    /// The plugin's own count beside it (Press's basket), when it has one.
    private func count(_ lab: any LabPlugin) -> String? {
        let n = lab.headerCount()
        return n > 0 ? lab.headerCountLabel(n) : nil
    }
}

/// One row of a plugins sheet: a 32 pt picture, the name, a line under it, and what's on the right.
private struct SheetRow: View {
    let lab: any LabPlugin
    let trailing: String?

    var body: some View {
        HStack(spacing: 12) {
            PluginArt(lab: lab, side: 32)
            // The count takes at most half the name's room, on one line with an ellipsis, so a long one ("5 in
            // <project>…") never squeezes the name out (adam, 27 Nov; android 7aa91ac6).
            NameAndCount {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: lab.title)
                        .font(.boar("ui.body"))
                        .foregroundStyle(.boar(.primary))
                        .lineLimit(1)
                    Text(verbatim: lab.body)
                        .font(.boar("ui.caption"))
                        .foregroundStyle(.boar(.muted))
                        .lineLimit(1)
                }
                if let trailing {
                    Text(verbatim: trailing)
                        .font(.boar("mono.xs").weight(.bold))
                        .foregroundStyle(.boar(.success))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
        .contentShape(Rectangle())
    }
}

/// The name on the left, filling what's left; the count on the right at its own width, but never more than half the
/// name's room, a third of the row (android `Modifier.weight(0.5f, fill = false)` beside the name's `weight(1f)`).
private struct NameAndCount: Layout {
    var spacing: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = split(proposal.width, subviews)
        let heights = subviews.indices.map { subviews[$0].sizeThatFits(ProposedViewSize(width: widths[$0], height: nil)).height }
        return CGSize(width: proposal.width ?? widths.reduce(0, +) + gap(subviews), height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = split(bounds.width, subviews)
        if let name = subviews.first {
            name.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: widths[0], height: nil))
        }
        if subviews.count > 1 {
            subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: ProposedViewSize(width: widths[1], height: nil))
        }
    }

    private func gap(_ subviews: Subviews) -> CGFloat { subviews.count > 1 ? spacing : 0 }

    /// The count's width (its ideal, at most a third), then the name's (the rest).
    private func split(_ width: CGFloat?, _ subviews: Subviews) -> [CGFloat] {
        guard subviews.count > 1 else { return [width ?? subviews.first?.sizeThatFits(.unspecified).width ?? 0] }
        let countIdeal = subviews[1].sizeThatFits(.unspecified).width
        guard let width else { return [subviews[0].sizeThatFits(.unspecified).width, countIdeal] }
        let count = min(countIdeal, max(0, width - spacing) / 3)
        return [max(0, width - spacing - count), count]
    }
}

private extension View {
    /// A row of the list on the Mac, where a plain Button in a List draws as a bordered push button.
    @ViewBuilder func listRowButton() -> some View {
        #if os(macOS)
        buttonStyle(.plain)
        #else
        self
        #endif
    }
}
