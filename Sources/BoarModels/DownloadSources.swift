import Foundation

/// Port of DownloadSources.kt. When a download moves to the asset's other source (`CatalogAsset.fallbackUrl`): the server
/// refused (a rate limit, a missing file, an error) or couldn't be reached. Not when the bytes themselves were wrong
/// (another copy of the same file would be too), nor for a stall mid-file, which resumes on the next attempt, nor for the
/// phone's own limits.
public enum DownloadSources {
    public static func tryNext(_ error: Error) -> Bool {
        switch error {
        case AssetStore.DownloadError.http: return true
        // Kotlin's bare IOException: connect failures, resets. Another host may answer.
        case AssetStore.DownloadError.network: return true
        case is AssetStore.DownloadError: return false
        case is CancellationError: return false
        case let e as URLError: return e.code != .cancelled
        default: return false
        }
    }
}
