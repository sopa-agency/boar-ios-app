import SwiftUI

/// One row pattern (android `SettingRow`, f5cc85bd, adam's mock-up of Nov 30): the title with a short note under it on the
/// left, the control on the right. Chat history, the speech engine and Start Over's rows use it.
struct SettingsActionRow<Trailing: View>: View {
    let title: Text
    let note: Text?
    @ViewBuilder let trailing: Trailing

    init(_ title: LocalizedStringKey, note: Text? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = Text(title)
        self.note = note
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                title
                if let note {
                    note
                        .boarText("ui.subtext")
                        .foregroundStyle(.boar(.muted))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
                .environment(\.settingsRowTitle, title)
        }
    }
}

extension EnvironmentValues {
    /// The row's title, so its button reads "Delete All Data, Delete" to VoiceOver instead of a bare "Delete".
    @Entry var settingsRowTitle: Text? = nil
}

/// The small button on a row's right (android `RowButton`): bordered, in the link color, or the danger color for one that
/// deletes. Bordered, so in a Form only the button takes the tap, not the whole row.
struct SettingsRowButton: View {
    let title: LocalizedStringKey
    var danger = false
    let action: () -> Void
    @Environment(\.settingsRowTitle) private var rowTitle

    init(_ title: LocalizedStringKey, danger: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.danger = danger
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .fontWeight(.semibold)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(.boar(danger ? .danger : .link))
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(rowTitle.map { $0 + Text(verbatim: ", ") + Text(title) } ?? Text(title))
    }
}
