import BoarCore
import BoarModels
import Foundation
import os
#if canImport(UIKit)
import UIKit
#endif

/// Model and pack downloads on a background `URLSession`: they keep going while BOAR is in the background or suspended,
/// and the system relaunches the app to finish them (`BoarApp` hands the events over through `.backgroundTask(.urlSession)`).
///
/// Same files and records as `AssetStore.download` (which stays the foreground path for tests and the engine): the file
/// lands at `<filesDir>/<asset.filename>`, its size is checked against the catalog, then `AssetStore.verify` hashes it and
/// writes `integrity.json`. Resumable two ways: the system's resume data of an interrupted task, or an HTTP Range request
/// from a partial file left by an earlier foreground download.
final class BackgroundDownloads: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let identifier = "team.sopa.boar.native.assets"
    static let shared = BackgroundDownloads()
    private static let log = BoarLog.logger("downloads")

    struct Progress: Sendable {
        var bytesDone: Int64
        var bytesTotal: Int64
        var verifying: Bool
    }

    /// One caller of `download` waiting on a transfer.
    private struct Waiter {
        var id: UUID
        var onProgress: @Sendable (Progress) -> Void
        var continuation: CheckedContinuation<Void, Error>
    }

    private struct Job {
        var asset: CatalogAsset
        var dest: URL
        /// Bytes already in a partial file the Range request continues.
        var rangeStart: Int64
        /// Everyone downloading this asset (Models and setup can ask for the same one): all are resumed at the end.
        var waiters: [Waiter]
        var finishedFile: Bool
        var failure: Error?
    }

    private let lock = OSAllocatedUnfairLock<[Int: Job]>(initialState: [:])
    private let eventsDone = OSAllocatedUnfairLock<[CheckedContinuation<Void, Never>]>(initialState: [])
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        config.allowsCellularAccess = true
        config.httpAdditionalHeaders = ["User-Agent": "BOAR-native", "Accept-Encoding": "identity"]
        config.timeoutIntervalForRequest = Double(AssetStore.inactivityTimeoutMs) / 1000
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private override init() { super.init() }

    /// Recreates the session at launch so transfers that finished while the app was gone are delivered.
    func activate() { _ = session }

    /// Called by the scene's `.backgroundTask(.urlSession)`: returns once the system delivered every pending event.
    func handleEvents() async {
        activate()
        await withCheckedContinuation { c in eventsDone.withLock { $0.append(c) } }
    }

    /// Downloads `asset` to its file and verifies it. Throws `AssetStore.DownloadError` like the foreground store.
    /// Cancelling the calling task cancels the transfer and keeps its resume data for the next attempt.
    func download(_ asset: CatalogAsset, store: AssetStore, filesDir: URL, catalog: Catalog, onProgress: @escaping @Sendable (Progress) -> Void) async throws {
        if asset.sourceUrl.isEmpty { throw AssetStore.DownloadError.noSource(label: asset.label) }
        guard let url = URL(string: asset.sourceUrl) else { throw AssetStore.DownloadError.noSource(label: asset.label) }
        let dest = filesDir.appending(path: asset.filename)
        try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        let partial = Self.size(dest) ?? 0
        if partial > asset.sizeBytes { try? FileManager.default.removeItem(at: dest) }

        // Range files of a segmented download count as downloaded bytes, not as used storage.
        let segments = ForegroundDownload.segmentFiles(of: dest)
        let check = StorageBudget.check(StorageBudget.Input(
            usedBytes: store.usedBytes(excluding: Set([dest.standardizedFileURL.path] + segments.map(\.path))),
            reservedBytes: 0, downloadBytes: asset.sizeBytes,
            alreadyDownloadedBytes: min(partial + segments.reduce(0) { $0 + $1.bytes }, asset.sizeBytes),
            freeDiskBytes: DiskSpace.freeBytes(at: filesDir), budgetBytes: catalog.storageBudgetBytes))
        if case .refused(_, _, let message) = check { throw AssetStore.DownloadError.storage(message: message) }

        if partial != asset.sizeBytes {
            // On screen: a plain session at full speed (one transfer per asset, shared by every caller). Off screen, or
            // when a background transfer of this asset is already running: the background session.
            if await Self.appIsActive(), await !hasBackgroundTask(asset.id) {
                try await foreground(asset, url: url, dest: dest, onProgress: onProgress)
            } else {
                try await transfer(asset, url: url, dest: dest, onProgress: onProgress)
            }
        }
        guard Self.size(dest) == asset.sizeBytes else {
            throw AssetStore.DownloadError.paused(label: asset.label, bytesDone: Self.size(dest) ?? 0, idleSeconds: AssetStore.inactivityTimeoutMs / 1000)
        }
        var file = dest
        AppPaths.excludeFromBackup(&file)
        onProgress(Progress(bytesDone: asset.sizeBytes, bytesTotal: asset.sizeBytes, verifying: true))
        let ok = try await Task.detached(priority: .utility) {
            try await store.verify(asset) { p in onProgress(Progress(bytesDone: p.bytesDone, bytesTotal: p.bytesTotal, verifying: true)) }
        }.value
        if !ok {
            store.delete(asset)
            throw AssetStore.DownloadError.checksum(label: asset.label)
        }
        Self.log.info("\(asset.id, privacy: .public): downloaded and verified")
    }

    // MARK: foreground

    private struct ForegroundJob {
        var task: Task<Void, Error>
        var listeners: [UUID: @Sendable (Progress) -> Void]
    }

    private let foregroundJobs = OSAllocatedUnfairLock<[String: ForegroundJob]>(initialState: [:])

    private func foreground(_ asset: CatalogAsset, url: URL, dest: URL, onProgress: @escaping @Sendable (Progress) -> Void) async throws {
        let listener = UUID()
        let total = asset.sizeBytes
        let jobs = foregroundJobs
        let task = jobs.withLock { all -> Task<Void, Error> in
            if var job = all[asset.id] {
                job.listeners[listener] = onProgress
                all[asset.id] = job
                return job.task
            }
            let headers = ["User-Agent": "BOAR-native", "Accept-Encoding": "identity"]
            let t = Task.detached(priority: .userInitiated) {
                defer { _ = jobs.withLock { $0.removeValue(forKey: asset.id) } }
                try await ForegroundDownload.run(url: url, dest: dest, label: asset.label, expectedBytes: total, headers: headers,
                                                 segments: Self.segments) { bytes in
                    let listeners = jobs.withLock { $0[asset.id].map { Array($0.listeners.values) } ?? [] }
                    for l in listeners { l(Progress(bytesDone: bytes, bytesTotal: total, verifying: false)) }
                }
            }
            all[asset.id] = ForegroundJob(task: t, listeners: [listener: onProgress])
            return t
        }
        try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            // The last caller to leave stops the transfer; the partial file stays for the next attempt.
            let last = jobs.withLock { all -> Bool in
                all[asset.id]?.listeners.removeValue(forKey: listener)
                return all[asset.id]?.listeners.isEmpty ?? false
            }
            if last { task.cancel() }
        }
    }

    /// Ranges per big file on screen (`BOAR_DL_SEGMENTS` overrides, for measuring).
    private static let segments = ProcessInfo.processInfo.environment["BOAR_DL_SEGMENTS"].flatMap(Int.init) ?? ForegroundDownload.defaultSegments

    private func hasBackgroundTask(_ assetId: String) async -> Bool {
        await session.allTasks.contains { $0.taskDescription == assetId && $0.state == .running }
    }

    @MainActor private static func appIsActive() -> Bool {
        #if canImport(UIKit)
        UIApplication.shared.applicationState == .active
        #else
        true
        #endif
    }

    // MARK: background

    private func transfer(_ asset: CatalogAsset, url: URL, dest: URL, onProgress: @escaping @Sendable (Progress) -> Void) async throws {
        let resumeFile = AppPaths.resumeDir.appending(path: "\(asset.id).data")
        // The background session continues the asset's file alone: range files of a segmented download are dropped.
        ForegroundDownload.removeSegments(of: dest)
        let existing = await session.allTasks.first { $0.taskDescription == asset.id && $0.state == .running }
        let task: URLSessionTask
        var rangeStart: Int64 = 0
        if let existing {
            // Still running from an earlier launch: attach to it.
            task = existing
            if existing.originalRequest?.value(forHTTPHeaderField: "Range") != nil { rangeStart = Self.size(dest) ?? 0 }
        } else if let data = try? Data(contentsOf: resumeFile) {
            // The resumed transfer continues the request it came from: a Range request appends to the partial file,
            // which is left untouched until a transfer finishes.
            try? FileManager.default.removeItem(at: resumeFile)
            rangeStart = Self.size(dest) ?? 0
            task = session.downloadTask(withResumeData: data)
        } else {
            var request = URLRequest(url: url)
            let partial = Self.size(dest) ?? 0
            if partial > 0 {
                request.setValue("bytes=\(partial)-", forHTTPHeaderField: "Range")
                rangeStart = partial
            }
            task = session.downloadTask(with: request)
        }
        task.taskDescription = asset.id
        let start = rangeStart
        let waiterId = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                let waiter = Waiter(id: waiterId, onProgress: onProgress, continuation: c)
                let joined = lock.withLock { jobs -> Bool in
                    if jobs[task.taskIdentifier] != nil {
                        jobs[task.taskIdentifier]!.waiters.append(waiter)
                        return true
                    }
                    jobs[task.taskIdentifier] = Job(asset: asset, dest: dest, rangeStart: start, waiters: [waiter], finishedFile: false, failure: nil)
                    return false
                }
                if !joined { task.resume() }
            }
        } onCancel: {
            // Someone else still waits for this transfer: only this caller stops waiting.
            let left = lock.withLock { jobs -> Waiter? in
                guard let job = jobs[task.taskIdentifier], job.waiters.count > 1,
                      let i = job.waiters.firstIndex(where: { $0.id == waiterId }) else { return nil }
                return jobs[task.taskIdentifier]!.waiters.remove(at: i)
            }
            if let left {
                left.continuation.resume(throwing: CancellationError())
            } else if let download = task as? URLSessionDownloadTask {
                download.cancel { data in
                    if let data { try? data.write(to: resumeFile, options: .atomic) }
                }
            } else {
                task.cancel()
            }
        }
    }

    // MARK: URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let job = lock.withLock({ $0[downloadTask.taskIdentifier] }) else { return }
        let p = Progress(bytesDone: job.rangeStart + totalBytesWritten, bytesTotal: job.asset.sizeBytes, verifying: false)
        for w in job.waiters { w.onProgress(p) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The temporary file disappears when this returns: move it now.
        let job = lock.withLock { $0[downloadTask.taskIdentifier] }
        let asset = job?.asset ?? downloadTask.taskDescription.flatMap { id in (try? Catalog.bundled())?.byId(id) }
        guard let asset else { return }
        let dest = job?.dest ?? AppPaths.filesDir.appending(path: asset.filename)
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        let fm = FileManager.default
        var failure: Error?
        do {
            if !(200..<300).contains(status) {
                failure = AssetStore.DownloadError.http(label: asset.label, code: status)
            } else if status == 206, let job, job.rangeStart > 0 {
                // A Range continuation: append the new bytes to the partial file.
                let out = try FileHandle(forWritingTo: dest)
                defer { try? out.close() }
                try out.seekToEnd()
                let input = try FileHandle(forReadingFrom: location)
                defer { try? input.close() }
                while let chunk = try input.read(upToCount: 4 << 20), !chunk.isEmpty { try out.write(contentsOf: chunk) }
            } else {
                if fm.fileExists(atPath: dest.path(percentEncoded: false)) { try fm.removeItem(at: dest) }
                try fm.moveItem(at: location, to: dest)
            }
        } catch {
            failure = AssetStore.DownloadError.storage(message: error.localizedDescription)
        }
        if let size = Self.size(dest), size > asset.sizeBytes {
            try? fm.removeItem(at: dest)
            failure = AssetStore.DownloadError.sizeChanged(label: asset.label, expectedBytes: asset.sizeBytes, serverBytes: size)
        }
        let outcome = failure
        lock.withLock {
            $0[downloadTask.taskIdentifier]?.finishedFile = true
            $0[downloadTask.taskIdentifier]?.failure = outcome
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let job = lock.withLock { $0.removeValue(forKey: task.taskIdentifier) }
        if let error, let id = task.taskDescription {
            let ns = error as NSError
            if let data = ns.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                try? data.write(to: AppPaths.resumeDir.appending(path: "\(id).data"), options: .atomic)
            }
        }
        guard let job else { return }
        var outcome: Error? = job.failure
        if outcome == nil, let error {
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled {
                outcome = CancellationError()
            } else if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorTimedOut {
                outcome = AssetStore.DownloadError.paused(label: job.asset.label, bytesDone: Self.size(job.dest) ?? 0, idleSeconds: AssetStore.inactivityTimeoutMs / 1000)
            } else {
                outcome = AssetStore.DownloadError.network(error.localizedDescription)
            }
        }
        for w in job.waiters {
            if let outcome { w.continuation.resume(throwing: outcome) } else { w.continuation.resume() }
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let waiting = eventsDone.withLock { list -> [CheckedContinuation<Void, Never>] in
            defer { list.removeAll() }
            return list
        }
        for c in waiting { c.resume() }
    }

    private static func size(_ url: URL) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)) else { return nil }
        return (attrs[.size] as? NSNumber)?.int64Value
    }
}
