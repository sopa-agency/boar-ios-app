import Foundation

/// How Press lays a text out in paragraphs (android engine `labs/PressSpacing.kt`; t9 0735, adam 27 Nov: a PDF page read
/// thin). A blank line between paragraphs used to print as a whole empty line; now each paragraph is laid out on its own
/// with a small gap (`PressPaper.paraGap`) after it. A list whose items have blank lines between them, as models often
/// write, closes up into one block.
public enum PressSpacing {
    // Java's \s and \d are ASCII-only: spelled out, so a Unicode space or digit doesn't change a split.
    private static let ws = #"[ \t\n\x{0B}\f\r]"#
    private static let blankLine = try! NSRegularExpression(pattern: #"\n"# + ws + #"*\n"#)
    private static let listItem = try! NSRegularExpression(pattern: "^" + ws + #"*(?:[-*•]|[0-9]+[.)])"# + ws + "+")

    /// `text`'s paragraphs, trimmed, none empty and none with an empty line in it; list items run together.
    public static func paragraphs(_ text: String) -> [String] {
        let ns = text as NSString
        var groups: [String] = []
        var at = 0
        for m in blankLine.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            groups.append(ns.substring(with: NSRange(location: at, length: m.range.location - at)))
            at = m.range.location + m.range.length
        }
        groups.append(ns.substring(from: at))
        let trimmed = groups
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\n \t\r")) }
            .filter { !PressDoc.isBlank($0) }
        var out: [String] = []
        for g in trimmed {
            if let prev = out.last, isList(prev), isList(g) { out[out.count - 1] = prev + "\n" + g } else { out.append(g) }
        }
        return out.map { $0.kotlinTrim() }
    }

    /// Every line of `block` is a list item ("- ", "• ", "1. ", "2) ").
    private static func isList(_ block: String) -> Bool {
        let lines = block.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }
            .filter { !PressDoc.isBlank(String($0)) }
        return !lines.isEmpty && lines.allSatisfy {
            let s = String($0)
            return listItem.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
        }
    }
}
