import SwiftUI

/// Shown once after a model closed the app while loading (not enough memory): what happened, and the way to Models.
struct LoadCrashNotice: View {
    let chat: ChatController
    @Environment(AppModel.self) private var model

    var body: some View {
        if let crash = chat.loadCrash {
            VStack(alignment: .leading) {
                Label {
                    Text(crash.fallbackLabel.isEmpty
                         ? "\(shortModelLabel(crash.crashedLabel)) closed BOAR while loading because this iPhone ran out of memory. Pick a smaller model."
                         : "\(shortModelLabel(crash.crashedLabel)) closed BOAR while loading because this iPhone ran out of memory, so BOAR is answering with \(shortModelLabel(crash.fallbackLabel)).")
                } icon: {
                    Image(systemName: Symbols.caution).foregroundStyle(.orange)
                }
                .font(.subheadline)
                HStack {
                    Button("Open Models", action: openModels)
                    Button("Dismiss", action: dismiss)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func openModels() {
        chat.loadCrash = nil
        model.selection = .screen(.models)
    }

    private func dismiss() {
        chat.loadCrash = nil
    }
}
