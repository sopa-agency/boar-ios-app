import SwiftUI

/// Online / Offline (ChatHeader.tsx StatusPill). BOAR doesn't need the connection: the popover says so.
struct OfflineBadge: View {
    let online: Bool
    @State private var explaining = false

    var body: some View {
        Button(online ? "Online" : "Offline", systemImage: online ? "wifi" : "airplane", action: explain)
            .accessibilityHint("Explains what BOAR does with the connection")
            .popover(isPresented: $explaining) {
                VStack(alignment: .leading) {
                    Text(online ? "You're online" : "You're offline").font(.headline)
                    Text(online
                         ? "BOAR doesn't need the internet: answers, search and your library all work on this iPhone. Only downloading models or packs uses the connection."
                         : "No internet connection. Everything works: answers, search and your library are all on this iPhone.")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding()
                .frame(idealWidth: 300)
                .presentationCompactAdaptation(.popover)
            }
    }

    private func explain() {
        explaining = true
    }
}
