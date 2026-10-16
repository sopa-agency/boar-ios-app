import Foundation

/// Sizes, speeds and times as the catalog cards print them (ModelsScreen.kt formatMB / formatSpeed / formatEta).
enum FeatureFormat {
    static func megabytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 MB" }
        if bytes >= 1024 * 1024 * 1024 { return String(format: "%.1f GB", locale: .init(identifier: "en_US_POSIX"), Double(bytes) / 1_073_741_824) }
        return String(format: "%.0f MB", locale: .init(identifier: "en_US_POSIX"), Double(bytes) / 1_048_576)
    }

    static func speed(_ bytesPerSecond: Double?) -> String? {
        guard let b = bytesPerSecond, b > 0 else { return nil }
        if b >= 1024 * 1024 { return String(format: "%.1f MB/s", locale: .init(identifier: "en_US_POSIX"), b / 1_048_576) }
        return String(format: "%.0f KB/s", locale: .init(identifier: "en_US_POSIX"), b / 1024)
    }

    static func eta(_ seconds: Double?) -> String? {
        guard let s = seconds, s > 0, s.isFinite else { return nil }
        return Duration.seconds(s.rounded(.up)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    static func gigabytes(_ bytes: Int64) -> String {
        String(format: "%.1f GB", locale: .init(identifier: "en_US_POSIX"), Double(bytes) / 1_073_741_824)
    }

    /// "850 ms" under a second, "2.4 s" above (EvaluationScreen.kt formatMs).
    static func milliseconds(_ ms: Double?) -> String {
        guard let ms else { return "—" }
        if ms < 1000 { return String(format: "%.0f ms", locale: .init(identifier: "en_US_POSIX"), ms) }
        return String(format: "%.1f s", locale: .init(identifier: "en_US_POSIX"), ms / 1000)
    }
}
