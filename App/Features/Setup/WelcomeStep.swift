import SwiftUI

/// Step 1: what BOAR is, and this iPhone's numbers.
struct WelcomeStep: View {
    let flow: SetupFlow

    var body: some View {
        List {
            Section {
                SetupFeatureRow(title: "Runs on your iPhone", detail: "The model and the library live on this iPhone. No cloud.", symbol: "iphone")
                SetupFeatureRow(title: "Works without internet", detail: "Once it's set up, every answer is made offline.", symbol: Symbols.offline)
                SetupFeatureRow(title: "Private by design", detail: "Your questions never leave your iPhone.", symbol: "lock")
                SetupFeatureRow(title: "Shows its sources", detail: "Every answer lists the passages behind it.", symbol: Symbols.sources)
            }
            Section("This iPhone") {
                LabeledContent("Memory") {
                    Text(flow.totalRamBytes, format: .byteCount(style: .memory))
                }
                LabeledContent("Free Space") {
                    if flow.freeDiskBytes >= 0 {
                        Text(flow.freeDiskBytes, format: .byteCount(style: .file))
                    } else {
                        Text(verbatim: "—")
                    }
                }
            }
            .monospacedDigit()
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
