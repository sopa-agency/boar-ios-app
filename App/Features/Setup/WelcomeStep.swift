import SwiftUI

/// Step 1 in Apple's "What's New" layout: the app glyph, a centered title, three feature rows and one button.
struct WelcomeStep: View {
    let flow: SetupFlow

    var body: some View {
        ScrollView {
            VStack(spacing: 44) {
                header
                VStack(alignment: .leading, spacing: 26) {
                    SetupFeatureRow(title: "Works in airplane mode", detail: "After a one-time download, every answer is made offline.", symbol: "airplane", color: .blue)
                    SetupFeatureRow(title: "Private by design", detail: "Your questions never leave this iPhone.", symbol: "lock.fill", color: .green)
                    SetupFeatureRow(title: "Shows its sources", detail: "Tap a number to read the exact passage behind an answer.", symbol: Symbols.sources, color: .orange)
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 40)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                deviceNote
                SetupBottomButton(title: "Continue", action: next)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 16) {
            Image(systemName: "books.vertical.fill")
                .font(.system(size: 38))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(.tint, in: .rect(cornerRadius: 18))
                .accessibilityHidden(true)
            Text("Welcome to BOAR")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("A research assistant that lives on your iPhone.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    /// This iPhone's numbers, as one quiet line above the button.
    private var deviceNote: some View {
        Group {
            if flow.freeDiskBytes >= 0 {
                Text("This iPhone: \(Text(flow.totalRamBytes, format: .byteCount(style: .memory))) memory, \(Text(flow.freeDiskBytes, format: .byteCount(style: .file))) free. Setup downloads once, over Wi‑Fi.")
            } else {
                Text("This iPhone: \(Text(flow.totalRamBytes, format: .byteCount(style: .memory))) memory. Setup downloads once, over Wi‑Fi.")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .monospacedDigit()
        .padding(.horizontal, 32)
    }

    private func next() {
        withAnimation { flow.next() }
    }
}
