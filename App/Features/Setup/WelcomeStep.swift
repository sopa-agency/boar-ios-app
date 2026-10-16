import BoarModels
import SwiftUI

/// Step 1: what BOAR is, and this iPhone's numbers.
struct WelcomeStep: View {
    let flow: SetupFlow

    var body: some View {
        List {
            Section {
                SetupFeatureRow(title: "Runs on your iPhone", detail: "The model and the library live on this phone. No cloud.", symbol: "iphone")
                SetupFeatureRow(title: "Works without internet", detail: "Once it's set up, every answer is made offline.", symbol: "airplane")
                SetupFeatureRow(title: "Private by design", detail: "Your questions never leave the phone.", symbol: "lock.shield")
                SetupFeatureRow(title: "Shows its sources", detail: "Every answer lists the passages behind it.", symbol: "books.vertical")
            }
            Section("This iPhone") {
                LabeledContent("Memory", value: Units.formatBytes(flow.totalRamBytes))
                LabeledContent("Free space", value: flow.freeDiskBytes >= 0 ? Units.formatBytes(flow.freeDiskBytes) : "—")
                LabeledContent("Runs on", value: String(localized: "Right on this iPhone"))
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Welcome to BOAR")
        .safeAreaInset(edge: .bottom) {
            SetupBottomButton(title: "Get Started", action: next)
        }
    }

    private func next() {
        withAnimation { flow.next() }
    }
}
