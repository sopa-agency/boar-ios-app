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
            Spacer(minLength: 0)
            if let trailing {
                Text(verbatim: trailing)
                    .font(.boar("mono.xs").weight(.bold))
                    .foregroundStyle(.boar(.success))
            }
        }
        .contentShape(Rectangle())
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
