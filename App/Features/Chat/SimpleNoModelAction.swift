import SwiftUI

/// BOAR Simple's way out of "no answer model", which the full app answers with Open Models (a screen the simple edition
/// doesn't have). A model on the device that its last load blocked (not enough memory) is tried again with less memory;
/// otherwise the setup's one-screen download starts again, skipping what is already there.
struct SimpleNoModelAction: View {
    let chat: ChatController
    @Environment(AppModel.self) private var model

    var body: some View {
        if let blocked = chat.blockedModelId {
            Button("Try Again with Less Memory") { chat.retryWithLessMemory(blocked) }
                .buttonStyle(.boarProminent)
        } else {
            Button("Download Now", action: model.downloadModelAgain)
                .buttonStyle(.boarProminent)
        }
    }
}
