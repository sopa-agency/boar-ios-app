import BoarModels
import Foundation
import os

/// One HTTP download straight to its file while BOAR is on screen. A default session runs at full network speed; the
/// background session (`BackgroundDownloads`) is scheduled by the system and was about 8× slower on an iPhone. It appends
/// to a partial file with a Range request, so the background session (or a retry) continues exactly where it stopped.
///
/// A big file comes down as `segments` byte ranges at once (one connection each: a single connection to the CDN tops out
/// well below the Wi-Fi). The asset's own file holds the first range and stays a plain prefix of the asset, so the
/// background session can always continue it; the other ranges land in `<file>.seg<i>` and are appended at the end.
final class ForegroundDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let label: String
    private let dest: URL
    /// The file holds the asset's bytes from `base` on; the request stops before `end`.
    private let base: Int64
    private let end: Int64
    private let onBytes: @Sendable (Int64) -> Void
    private var start: Int64
    private var handle: FileHandle?
    private var written: Int64 = 0
    private var buffer = Data()
    private var failure: Error?
    private var continuation: CheckedContinuation<Void, Error>?
    private static let flushBytes = 4 << 20
    /// Files at least this big are split into ranges.
    static let segmentMinBytes: Int64 = 64 << 20
    static let defaultSegments = 4

    private init(label: String, dest: URL, base: Int64, end: Int64, start: Int64, onBytes: @escaping @Sendable (Int64) -> Void) {
        self.label = label; self.dest = dest; self.base = base; self.end = end; self.start = start; self.onBytes = onBytes
    }

    /// Downloads `url` into `dest` (continuing a partial file and its range files); `onBytes` gets the asset's bytes so far.
    static func run(url: URL, dest: URL, label: String, expectedBytes: Int64, headers: [String: String],
                    segments: Int = defaultSegments, onBytes: @escaping @Sendable (Int64) -> Void) async throws {
        let partial = size(dest) ?? 0
        if partial >= expectedBytes { return removeSegments(of: dest) }
        let n = expectedBytes >= segmentMinBytes ? max(1, segments) : 1
        // Fixed boundaries, so a retry finds its range files again; ranges the asset's file already covers are dropped.
        let bounds = (0...n).map { expectedBytes * Int64($0) / Int64(n) }
        let first = bounds.firstIndex { $0 > partial }! - 1
        var parts: [(file: URL, base: Int64, end: Int64)] = [(dest, 0, bounds[first + 1])]
        for i in 1..<n {
            if i <= first { try? FileManager.default.removeItem(at: segment(of: dest, i)); continue }
            parts.append((segment(of: dest, i), bounds[i], bounds[i + 1]))
        }
        let ranged = parts.count > 1
        let ranges = parts
        let done = OSAllocatedUnfairLock(initialState: parts.map { p in min(size(p.file) ?? 0, p.end - p.base) })
        try await withThrowingTaskGroup(of: Void.self) { group in
            for (k, p) in ranges.enumerated() {
                group.addTask {
                    try await one(url: url, dest: p.file, label: label, base: p.base, end: p.end, ranged: ranged, headers: headers) { bytes in
                        let sum = done.withLock { d in d[k] = bytes; return d.reduce(0, +) }
                        onBytes(sum)
                    }
                }
            }
            try await group.waitForAll()
        }
        // Stitch: append each range file to the asset's file, in order.
        guard size(dest) == parts[0].end else { throw AssetStore.DownloadError.network("range 0 incomplete") }
        if parts.count > 1 {
            let out = try FileHandle(forWritingTo: dest)
            defer { try? out.close() }
            try out.seekToEnd()
            for p in parts.dropFirst() {
                guard size(p.file) == p.end - p.base else { throw AssetStore.DownloadError.network("range \(p.base) incomplete") }
                let input = try FileHandle(forReadingFrom: p.file)
                defer { try? input.close() }
                while let chunk = try input.read(upToCount: 8 << 20), !chunk.isEmpty { try out.write(contentsOf: chunk) }
            }
            try out.synchronize()
            removeSegments(of: dest)
        }
    }

    /// Range files of `dest` left by an interrupted segmented download.
    static func removeSegments(of dest: URL) {
        for i in 1..<16 { try? FileManager.default.removeItem(at: segment(of: dest, i)) }
    }

    /// Paths and bytes of `dest`'s range files on disk (storage checks count them as downloaded).
    static func segmentFiles(of dest: URL) -> [(path: String, bytes: Int64)] {
        (1..<16).compactMap { i in
            let u = segment(of: dest, i)
            return size(u).map { (u.standardizedFileURL.path, $0) }
        }
    }

    private static func segment(of dest: URL, _ i: Int) -> URL {
        dest.deletingLastPathComponent().appending(path: dest.lastPathComponent + ".seg\(i)")
    }

    private static func size(_ url: URL) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.size] as? NSNumber)?.int64Value
    }

    /// One range `[base + file size, end)` appended to `dest`; `onBytes` gets the file's size so far.
    private static func one(url: URL, dest: URL, label: String, base: Int64, end: Int64, ranged: Bool, headers: [String: String],
                            onBytes: @escaping @Sendable (Int64) -> Void) async throws {
        let partial = size(dest) ?? 0
        if partial >= end - base { return }
        let delegate = ForegroundDownload(label: label, dest: dest, base: base, end: end, start: partial, onBytes: onBytes)
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = headers
        config.timeoutIntervalForRequest = Double(AssetStore.inactivityTimeoutMs) / 1000
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: queue)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        if base + partial > 0 || ranged {
            request.setValue("bytes=\(base + partial)-\(end - 1)", forHTTPHeaderField: "Range")
        }
        let task = session.dataTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                queue.addOperation {
                    delegate.continuation = c
                    task.resume()
                }
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            failure = AssetStore.DownloadError.http(label: label, code: status)
            return completionHandler(.cancel)
        }
        let fm = FileManager.default
        let path = dest.path(percentEncoded: false)
        do {
            // 200 to a Range request: the server sends the whole file again. The asset's own file starts over; a range
            // file can't use it.
            if status == 200 && base > 0 {
                failure = AssetStore.DownloadError.network("no range support")
                return completionHandler(.cancel)
            }
            if status == 200 || !fm.fileExists(atPath: path) {
                start = 0
                fm.createFile(atPath: path, contents: nil)
            }
            let h = try FileHandle(forWritingTo: dest)
            if status == 200 { try h.truncate(atOffset: 0) } else { try h.seekToEnd() }
            handle = h
            completionHandler(.allow)
        } catch {
            failure = AssetStore.DownloadError.storage(message: error.localizedDescription)
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        buffer.append(data)
        if buffer.count >= Self.flushBytes { flush() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        flush()
        try? handle?.close()
        handle = nil
        let size = start + written
        if failure == nil, let error {
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled {
                failure = CancellationError()
            } else if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorTimedOut {
                failure = AssetStore.DownloadError.paused(label: label, bytesDone: size, idleSeconds: AssetStore.inactivityTimeoutMs / 1000)
            } else {
                failure = AssetStore.DownloadError.network(error.localizedDescription)
            }
        }
        if failure == nil, size > end - base {
            try? FileManager.default.removeItem(at: dest)
            failure = AssetStore.DownloadError.sizeChanged(label: label, expectedBytes: end, serverBytes: base + size)
        }
        let c = continuation
        continuation = nil
        if let failure { c?.resume(throwing: failure) } else { c?.resume() }
    }

    private func flush() {
        guard !buffer.isEmpty, let handle, failure == nil else { buffer.removeAll(keepingCapacity: true); return }
        do {
            try handle.write(contentsOf: buffer)
            written += Int64(buffer.count)
            onBytes(start + written)
        } catch {
            failure = AssetStore.DownloadError.storage(message: error.localizedDescription)
        }
        buffer.removeAll(keepingCapacity: true)
    }
}
