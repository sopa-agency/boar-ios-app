import SwiftUI

/// Status lines under the navigation bar: Deep Research on, the model loading, a load crash.
struct ChatBanners: View {
    let chat: ChatController

    var body: some View {
        VStack(alignment: .leading) {
            if chat.deepResearch && !chat.researchBannerHidden {
                ChatBanner(symbol: "flask", text: "Deep Research: decompose, search locally, synthesize", onClose: chat.hideResearchBanner)
            }
            if chat.loadingModel {
                ChatBanner(symbol: nil, text: "Loading the model on this iPhone…", onClose: nil)
            }
            if let crash = chat.loadCrash {
                ChatBanner(symbol: "exclamationmark.triangle",
                           text: crash.fallbackLabel.isEmpty
                               ? "\(crash.crashedLabel) closed the app while loading (not enough memory). Pick a smaller model in Models."
                               : "\(crash.crashedLabel) closed the app while loading (not enough memory), so BOAR is answering with \(crash.fallbackLabel).",
                           onClose: clearCrash)
            }
        }
    }

    private func clearCrash() {
        chat.loadCrash = nil
    }
}
