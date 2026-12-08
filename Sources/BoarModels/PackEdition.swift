import Foundation

/// A pack's edition in its file name, `<id>-2026.12.sqlite` (adam, Dec 7, "a+b"): a new edition is a new file, so it
/// never resumes into the old one, and a published edition never changes. A file without an edition (`<id>.sqlite`) is
/// the same pack's first one (PackEdition.kt).
public enum PackEdition {
    /// "2026.12" for `<id>-2026.12.sqlite`; nil for a name without an edition.
    public static func editionOf(_ name: String) -> String? {
        name.firstMatch(of: /-(\d{4}\.\d{2})\.sqlite$/).map { String($0.output.1) }
    }

    /// Whether `name` is an edition of the pack `id`: `<id>.sqlite` or `<id>-YYYY.MM.sqlite`, nothing else.
    public static func sameEdition(_ id: String, _ name: String) -> Bool {
        let stem = name.hasSuffix(".sqlite") ? String(name.dropLast(".sqlite".count)) : nil
        guard let stem else { return false }
        if stem == id { return true }
        guard stem.hasPrefix(id + "-") else { return false }
        return stem.dropFirst(id.count + 1).wholeMatch(of: /\d{4}\.\d{2}/) != nil
    }

    /// Other editions of `asset`'s pack beside `file`, newest first.
    public static func others(_ asset: CatalogAsset, file: URL) -> [URL] {
        let dir = file.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false))) ?? []
        return names
            .filter { name in
                var isDir: ObjCBool = false
                let exists = FileManager.default.fileExists(atPath: dir.appending(path: name).path(percentEncoded: false), isDirectory: &isDir)
                return exists && !isDir.boolValue && name != file.lastPathComponent && sameEdition(asset.id, name)
            }
            // By edition: a name without one is the first, the oldest (CodeRabbit). The sort is stable, like Kotlin's.
            .enumerated().sorted { l, r in
                let a = editionOf(l.element) ?? "", b = editionOf(r.element) ?? ""
                return a != b ? a > b : l.offset < r.offset
            }
            .map { dir.appending(path: $0.element) }
    }
}
