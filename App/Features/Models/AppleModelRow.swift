import BoarAppleAI
import BoarModels
import SwiftUI

/// Apple's on-device model, with its availability on this iPhone (iPhone 13: not eligible).
struct AppleModelRow: View {
    let controller: ModelsController
    @State private var availability = AppleModelAvailability.current

    private var active: Bool { controller.services.backend == .apple && availability.isAvailable }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent {
                StatusBadge(state: active ? .active : availability.isAvailable ? .ready : .unavailable)
            } label: {
                Label("Apple On-Device Model", systemImage: "apple.intelligence")
                    .font(.headline)
            }
            Text(availability.isAvailable
                 ? "Apple Intelligence's language model, already on this iPhone. Nothing to download."
                 : "\(availability.userMessage)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if availability.isAvailable && !active {
                if controller.activating == "apple" {
                    ProgressView("Loading model…")
                } else {
                    Button("Use This Model", action: controller.useApple)
                        .buttonStyle(.bordered)
                        .disabled(controller.activating != nil)
                }
            } else if active {
                Label("Answering now", systemImage: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.tint)
            }
        }
        .task { availability = AppleModelAvailability.current }
    }
}
