#if DEBUG
import BoarModels
import CryptoKit
import Foundation
import os

/// `BOAR_DLBENCH=<asset id>,…` (DEBUG): downloads each asset into a temporary folder once per count in
/// `BOAR_DLBENCH_SEGMENTS` (default `1,4`), hashes it, logs the timings (`debug-dl` lines) and deletes it. Measures the
/// setup download on a device without touching the installed models.
enum DebugDownload {
    private static let log = Logger(subsystem: "team.sopa.boar", category: "debug-dl")

    static func runIfRequested() async {
        let env = ProcessInfo.processInfo.environment
        guard let raw = env["BOAR_DLBENCH"], !raw.isEmpty, let catalog = try? Catalog.bundled() else { return }
        let counts = (env["BOAR_DLBENCH_SEGMENTS"] ?? "1,4").split(separator: ",").compactMap { Int($0) }
        let dir = FileManager.default.temporaryDirectory.appending(path: "dlbench")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for id in raw.split(separator: ",").map(String.init) {
            guard let a = catalog.byId(id), let url = URL(string: a.sourceUrl) else { log.error("unknown \(id, privacy: .public)"); continue }
            for n in counts {
                let dest = dir.appending(path: a.filename)
                try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: dest)
                ForegroundDownload.removeSegments(of: dest)
                let t0 = ContinuousClock.now
                var retries = 0
                // Like setup: a dropped connection is retried from the bytes on disk.
                while retries <= 3 {
                    do {
                        try await ForegroundDownload.run(url: url, dest: dest, label: a.label, expectedBytes: a.sizeBytes,
                                                         headers: ["User-Agent": "BOAR-native", "Accept-Encoding": "identity"],
                                                         segments: n) { _ in }
                        break
                    } catch {
                        retries += 1
                        log.error("\(id, privacy: .public) seg=\(n) retry \(retries): \(error.localizedDescription, privacy: .public)")
                    }
                }
                if retries > 3 { continue }
                let dl = (ContinuousClock.now - t0) / .milliseconds(1)
                let t1 = ContinuousClock.now
                var hasher = SHA256()
                if let h = try? FileHandle(forReadingFrom: dest) {
                    while let chunk = try? h.read(upToCount: 8 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
                    try? h.close()
                }
                let ok = hasher.finalize().map { String(format: "%02x", $0) }.joined() == a.sha256.lowercased()
                let hash = (ContinuousClock.now - t1) / .milliseconds(1)
                let mbps = Double(a.sizeBytes) / 1e6 / max(dl, 1) * 1000
                log.info("\(id, privacy: .public) seg=\(n) retries=\(retries) bytes=\(a.sizeBytes) download_ms=\(Int(dl)) MBps=\(String(format: "%.1f", mbps), privacy: .public) hash_ms=\(Int(hash)) sha_ok=\(ok)")
                try? FileManager.default.removeItem(at: dest)
            }
        }
        log.info("done")
    }
}
#endif
