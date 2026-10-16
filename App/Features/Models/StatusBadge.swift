import SwiftUI

/// A catalog entry's state, as secondary text beside its name (the active one in the tint).
struct StatusBadge: View {
    enum State { case downloading, notOnDisk, active, cached, ready, unavailable }
    let state: State

    private var text: LocalizedStringKey {
        switch state {
        case .downloading: "Downloading"
        case .notOnDisk: "Not on Device"
        case .active: "Active"
        case .cached: "On Device"
        case .ready: "Ready"
        case .unavailable: "Unavailable"
        }
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(state == .active ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    }
}
