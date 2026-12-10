import Foundation

/// How a pack's description shows on its card while setup downloads and in the pack views (adam, Dec 7): over `limit`
/// characters it is cut at the last word that ends at or before `limit`, and the card adds "… more" to expand it
/// (PackDescription.kt). Lengths and cuts are in UTF-16 units, as Kotlin's.
public enum PackDescription {
    public static let limit = 120

    /// The cut text, or nil when `text` fits whole (no "more" link). The cut never splits a word: it ends where the next
    /// character is a space, and drops a comma, semicolon or colon left at its end (a full stop stays). One word longer
    /// than `limit` is the only case cut inside a word.
    public static func cut(_ text: String, limit: Int = PackDescription.limit) -> String? {
        let trimmed = Array(text.trimmingCharacters(in: .whitespacesAndNewlines).utf16)
        if trimmed.count <= limit { return nil }
        func string(_ units: ArraySlice<UInt16>) -> String { String(decoding: units, as: UTF16.self) }
        // The last space at or before the limit: the text before it ends a word.
        let space = trimmed[0...limit].lastIndex(of: 0x20)
        let head = string(space.map { $0 > 0 ? trimmed[0..<$0] : trimmed[0..<limit] } ?? trimmed[0..<limit])
        let ws = CharacterSet.whitespacesAndNewlines
        func trimEnd(_ s: String, _ drop: CharacterSet) -> String {
            var scalars = Array(s.unicodeScalars)
            while let last = scalars.last, drop.contains(last) { scalars.removeLast() }
            return String(String.UnicodeScalarView(scalars))
        }
        let cut = trimEnd(trimEnd(trimEnd(head, ws), CharacterSet(charactersIn: ",;:")), ws)
        return cut.isEmpty ? string(trimmed[0..<limit]) : cut
    }
}
