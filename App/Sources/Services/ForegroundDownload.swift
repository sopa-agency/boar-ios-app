import BoarModels
import Foundation

/// One HTTP download straight to its file while BOAR is on screen. A default session runs at full network speed; the
/// background session (`BackgroundDownloads`) is scheduled by the system and was about 8× slower on an iPhone. It appends
/// to a partial file with a Range request, so the background session (or a retry) continues exactly where it stopped.
final class ForegroundDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let label: String
    private let dest: URL
    private let expectedBytes: Int64
    private let onBytes: @Sendable (Int64) -> Void
    private var start: Int64
    private var handle: FileHandle?
    private var written: Int64 = 0
    private var buffer = Data()
    private var failure: Error?
    private var continuation: CheckedContinuation<Void, Error>?
    private static let flushBytes = 4 << 20

    private init(label: String, dest: URL, expectedBytes: Int64, start: Int64, onBytes: @escaping @Sendable (Int64) -> Void) {
        self.label = label; self.dest = dest; self.expectedBytes = expectedBytes; self.start = start; self.onBytes = onBytes
    }

    /// Downloads `url` into `dest` (continuing a partial file); `onBytes` gets the file's size so far.
    static func run(url: URL, dest: URL, label: String, expectedBytes: Int64, headers: [String: String],
                    onBytes: @escaping @Sendable (Int64) -> Void) async throws {
        let partial = (try? FileManager.default.attributesOfItem(atPath: dest.path(percentEncoded: false))[.size] as? NSNumber)?.int64Value ?? 0
        if partial >= expectedBytes { return }
        let delegate = ForegroundDownload(label: label, dest: dest, expectedBytes: expectedBytes, start: partial, onBytes: onBytes)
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
        if partial > 0 { request.setValue("bytes=\(partial)-", forHTTPHeaderField: "Range") }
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
            // 200 to a Range request: the server sends the whole file again, so start over.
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
        if failure == nil, size > expectedBytes {
            try? FileManager.default.removeItem(at: dest)
            failure = AssetStore.DownloadError.sizeChanged(label: label, expectedBytes: expectedBytes, serverBytes: size)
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
