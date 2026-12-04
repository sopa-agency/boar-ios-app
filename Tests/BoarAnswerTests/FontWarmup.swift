import CoreText
import Foundation

/// CoreText starts its global font registry on the first font asked for, with a round trip to the font server. When many
/// tests ask at once (Swift Testing runs them in parallel on the cooperative pool), every worker thread waits for the one
/// that started it and the run hangs. The tests that lay text out `await FontWarmup.ready()` first: it starts the registry
/// on a plain thread while the tests wait without holding a worker.
enum FontWarmup {
    private static let warmed = Task<Void, Never> {
        await withCheckedContinuation { done in
            Thread.detachNewThread {
                _ = CTFontCreateWithName("Georgia" as CFString, 12, nil)
                _ = CTFontCreateUIFontForLanguage(.system, 12, nil)
                _ = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
                done.resume()
            }
        }
    }

    static func ready() async { await warmed.value }
}
