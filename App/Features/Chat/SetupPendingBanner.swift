import SwiftUI

/// Setup still running under the chat (opened after a failed download; android SetupPendingBanner): where it is, or what
/// failed with Try Again. A tap opens the download's details.
struct SetupPendingBanner: View {
    let flow: SetupFlow
    let onOpen: () -> Void
    @Environment(\.palette) private var palette

    private var failed: Bool { !flow.failed.isEmpty || flow.indexPhase == .error }
    private var percent: Int { flow.totalBytes > 0 ? Int(flow.doneBytes * 100 / flow.totalBytes) : 0 }
    private var text: String {
        failed ? String(localized: "A download failed. BOAR answers once setup finishes. Tap to see.")
            : String(localized: "Setting up: \(percent)%. BOAR answers once it's done.")
    }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onOpen) {
                Text(verbatim: text)
                    .font(.boar("ui.caption"))
                    .foregroundStyle(Color(failed ? palette.crimson400 : palette.textAccentAmber))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if !flow.failed.isEmpty {
                Button("Try Again", action: flow.retry)
                    .font(.boar("ui.caption").bold())
                    .foregroundStyle(Color(palette.textAccentEmerald))
                    .buttonStyle(.plain)
                    .padding(6)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(failed ? palette.crimsonBgSubtle : palette.amberBgSubtle))
        .accessibilityIdentifier("setupPendingBanner")
    }
}
