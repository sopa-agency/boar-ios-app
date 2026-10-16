import SwiftUI

/// An answer's text (port of android `MarkdownMessage`, itself components/MarkdownMessage.tsx): ``` code blocks,
/// # / ## / ### headings, "- " and "* " bullets, numbered lines, and inline markdown (`code`, **bold**, *italic*, links)
/// through `AttributedString`. Citations "[n]" become links to `boar-source://n`, which the chat opens as the passage.
struct MarkdownText: View {
    let text: String
    /// Citations past this count stay plain text (cleanCitations already dropped invented ones once the answer ended).
    let sourceCount: Int
    @Environment(\.boarTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(MarkdownBlocks.parse(text).enumerated()), id: \.offset) { _, block in
                switch block {
                case .code(let code, let language):
                    VStack(alignment: .leading, spacing: 4) {
                        if !language.isEmpty {
                            Text(language.uppercased()).font(BrandFont.monoSmall).foregroundStyle(.secondary)
                        }
                        ScrollView(.horizontal) {
                            Text(code).font(BrandFont.code).textSelection(.enabled)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.background, in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.border, lineWidth: 1))
                case .heading(let level, let content):
                    Text(inline(content))
                        .font(level == 1 ? BrandFont.titleLarge : level == 2 ? BrandFont.title : BrandFont.titleSmall)
                        .foregroundStyle(level == 3 ? theme.accentSecondary : theme.textPrimary)
                        .padding(.top, level == 1 ? 8 : 4)
                        .accessibilityAddTraits(.isHeader)
                case .bullet(let marker, let content):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(marker)
                            .font(marker == "•" ? BrandFont.bodyBold : BrandFont.bodyMedium)
                            .foregroundStyle(theme.accent)
                            .accessibilityHidden(marker == "•")
                        Text(inline(content)).font(BrandFont.bodyLarge)
                    }
                case .paragraph(let content):
                    Text(inline(content)).font(BrandFont.bodyLarge)
                }
            }
        }
        .foregroundStyle(theme.textPrimary)
        .textSelection(.enabled)
    }

    private func inline(_ s: String) -> AttributedString {
        MarkdownBlocks.inline(s, sourceCount: sourceCount, citationColor: theme.accentSecondary)
    }
}

enum MarkdownBlocks {
    enum Block: Equatable {
        case code(String, language: String)
        case heading(Int, String)
        case bullet(String, String)
        case paragraph(String)
    }

    private static let fence = try! NSRegularExpression(pattern: "```([a-zA-Z0-9_-]*)\\n([\\s\\S]*?)(```|$)")
    private static let numbered = try! NSRegularExpression(pattern: "^([0-9]+[.)])\\s+(.*)$")
    private static let citation = try! NSRegularExpression(pattern: "\\[([0-9]+)\\](?!\\()")

    static func parse(_ text: String) -> [Block] {
        var out: [Block] = []
        let ns = text as NSString
        var last = 0
        for m in fence.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if m.range.location > last { out += lines(ns.substring(with: NSRange(location: last, length: m.range.location - last))) }
            var code = ns.substring(with: m.range(at: 2))
            if code.hasSuffix("\n") { code.removeLast() }
            out.append(.code(code, language: ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)))
            last = m.range.location + m.range.length
        }
        if last < ns.length { out += lines(ns.substring(from: last)) }
        return out
    }

    private static func lines(_ s: String) -> [Block] {
        var out: [Block] = []
        var paragraph: [String] = []
        func flush() {
            if !paragraph.isEmpty { out.append(.paragraph(paragraph.joined(separator: "\n"))) }
            paragraph = []
        }
        for line in s.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { flush(); continue }
            if t.hasPrefix("### ") { flush(); out.append(.heading(3, String(t.dropFirst(4)))) }
            else if t.hasPrefix("## ") { flush(); out.append(.heading(2, String(t.dropFirst(3)))) }
            else if t.hasPrefix("# ") { flush(); out.append(.heading(1, String(t.dropFirst(2)))) }
            else if t.hasPrefix("- ") || t.hasPrefix("* ") || t.hasPrefix("• ") { flush(); out.append(.bullet("•", String(t.dropFirst(2)))) }
            else if let m = numbered.firstMatch(in: t, range: NSRange(location: 0, length: (t as NSString).length)) {
                flush()
                out.append(.bullet((t as NSString).substring(with: m.range(at: 1)), (t as NSString).substring(with: m.range(at: 2))))
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return out
    }

    /// Inline markdown, with "[n]" (1…sourceCount) turned into source links.
    static func inline(_ s: String, sourceCount: Int, citationColor: Color) -> AttributedString {
        let ns = s as NSString
        let linked = NSMutableString(string: s)
        for m in citation.matches(in: s, range: NSRange(location: 0, length: ns.length)).reversed() {
            guard let n = Int(ns.substring(with: m.range(at: 1))), n >= 1, n <= sourceCount else { continue }
            linked.replaceCharacters(in: m.range, with: "[\\[\(n)\\]](boar-source://\(n))")
        }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        var out = (try? AttributedString(markdown: linked as String, options: options)) ?? AttributedString(s)
        for run in out.runs {
            guard let url = run.link, url.scheme == "boar-source" else { continue }
            out[run.range].foregroundColor = citationColor
            out[run.range].font = BrandFont.captionSemibold
            out[run.range].baselineOffset = 4
        }
        return out
    }
}
