import SwiftUI

/// A finished answer's search, collapsed: "Searched 3 sources · 21 sec", opening to the numbered sources (each opens
/// the passage the model read). An answer that didn't search says how long it took.
struct SourcesList: View {
    let message: ChatItem
    let technicalDetails: Bool
    let onOpen: (ChatSource) -> Void
    @State private var expanded = false

    private var duration: String? {
        guard let s = message.answerSeconds ?? message.receipt.map({ $0.totalMs / 1000 }) else { return nil }
        return Duration.seconds(max(1, s.rounded())).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated))
    }

    var body: some View {
        if !message.sources.isEmpty {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading) {
                    ForEach(message.sources) { source in
                        SourceButton(source: source, technicalDetails: technicalDetails, onOpen: onOpen)
                    }
                }
            } label: {
                Label {
                    title
                } icon: {
                    Image(systemName: Symbols.sources)
                }
                .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .tint(.secondary)
        } else if let duration, !message.text.isEmpty {
            Label("Answered in \(duration)", systemImage: "clock")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var title: Text {
        let n = message.sources.count
        if let duration { return Text("Searched ^[\(n) source](inflect: true) · \(duration)") }
        return Text("^[\(n) source](inflect: true)")
    }
}
