import BoarCore
import Foundation
import os

/// Shows a streamed answer a few characters at a time instead of a token at a time.
///
/// The model hands over text in bursts (a token is 1–6 characters, ~11 a second on the iPhone 13, often several at
/// once), so the answer used to grow in jumps. Every tick (~30 a second) the pacer shows a share of what was received
/// but isn't on screen yet: the reveal speed follows the model's own rate, the screen trails it by a fraction of a
/// second, and it never invents speed the model doesn't have.
@MainActor
final class RevealPacer {
    private static let tick = Duration.milliseconds(33)
    /// Share of the backlog shown per tick while streaming: at 11 tokens a second the screen trails by ~0.1 s.
    private static let share = 0.12
    /// Once the stream ended, the rest comes in within this long instead of in one jump.
    private static let drain = Duration.milliseconds(400)
    /// `BOAR_REVEAL=0` in the launch environment shows tokens as they arrive (the device A/B: text_cadence.py).
    private static let enabled = ProcessInfo.processInfo.environment["BOAR_REVEAL"] != "0"

    private static let log = BoarLog.logger("perf")

    private var received: [Character] = []
    private var shown = 0
    private var task: Task<Void, Never>?
    private let apply: (String) -> Void
    /// What reached the screen: characters added per update, for the `reveal` log line.
    private var stepChars: [Int] = []
    private var lastShownCount = 0
    private var firstUpdate: ContinuousClock.Instant?

    init(apply: @escaping (String) -> Void) {
        self.apply = apply
    }

    private func show(_ text: String, count: Int) {
        if firstUpdate == nil { firstUpdate = .now }
        stepChars.append(count - lastShownCount)
        lastShownCount = count
        apply(text)
    }

    /// Everything the model wrote so far.
    func receive(_ text: String) {
        guard Self.enabled else { return show(text, count: text.count) }
        received = Array(text)
        if task == nil { task = Task { await self.run() } }
    }

    /// The stream ended (or stopped): reveals the rest quickly, then the full text.
    func finish() async {
        task?.cancel()
        task = nil
        let deadline = ContinuousClock.now + Self.drain
        while shown < received.count, ContinuousClock.now < deadline {
            step(share: 0.3)
            try? await Task.sleep(for: Self.tick)
        }
        if shown < received.count {
            shown = received.count
            show(String(received), count: shown)
        }
        logSteps()
    }

    /// "[perf] reveal pacer 412 updates in 38.1 s (10.8/s), chars per update median 1, p90 2, max 4": the device A/B of
    /// how evenly the text grew (BOAR_REVEAL=0 logs the same for raw tokens).
    private func logSteps() {
        guard !stepChars.isEmpty, let firstUpdate else { return }
        let d = ContinuousClock.now - firstUpdate
        let seconds = Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
        let sorted = stepChars.sorted()
        let at = { (q: Double) in sorted[min(sorted.count - 1, Int(q * Double(sorted.count)))] }
        Self.log.notice("reveal \(Self.enabled ? "pacer" : "tokens", privacy: .public) \(sorted.count) updates in \(String(format: "%.1f", seconds), privacy: .public) s (\(String(format: "%.1f", Double(sorted.count) / max(seconds, 0.001)), privacy: .public)/s), chars per update median \(at(0.5)), p90 \(at(0.9)), max \(sorted.last!)")
    }

    private func run() async {
        while !Task.isCancelled, shown < received.count {
            step(share: Self.share)
            try? await Task.sleep(for: Self.tick)
        }
        task = nil
    }

    private func step(share: Double) {
        let backlog = received.count - shown
        guard backlog > 0 else { return }
        shown += max(1, Int((Double(backlog) * share).rounded(.up)))
        show(String(received[..<shown]), count: shown)
    }
}
