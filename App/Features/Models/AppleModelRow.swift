import BoarAppleAI
import SwiftUI

/// Apple's on-device model, in the same row shape as the catalog: tapping it switches to it when this iPhone has
/// Apple Intelligence (iPhone 13: not eligible, so it sits under "Needs a Bigger iPhone").
struct AppleModelRow: View {
    let controller: ModelsController
    let availability: AppleModelAvailability

    private var active: Bool { controller.services.backend == .apple && availability.isAvailable }
    private var loading: Bool { controller.activating == "apple" }

    var body: some View {
        HStack {
            Button(action: controller.useApple) {
                Label {
                    VStack(alignment: .leading) {
                        Text("Apple Intelligence")
                            .foregroundStyle(availability.isAvailable ? .primary : .secondary)
                        Group {
                            if loading {
                                Text("Loading…")
                            } else if availability.isAvailable {
                                Text("Built into iOS, nothing to download")
                            } else {
                                Text("Needs an iPhone with Apple Intelligence")
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "apple.intelligence")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!availability.isAvailable || active || controller.activating != nil)

            if loading {
                ProgressView()
            } else if active {
                Image(systemName: Symbols.active)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .accessibilityLabel("In use")
            }
        }
    }
}
