import BoarCore
import Foundation

/// A credit line a source asks for, shown in About only while a pack with that source is installed (licence audit, Dec 5).
public enum PackCredit: Sendable, Hashable { case wikipediaEn, wikipediaPt, cdc, nlm }

/// One source a pack names in its meta.sources: "enwiki" with 49,156 articles, "wikisource" with its licence.
public struct PackSourceEntry: Sendable, Equatable {
    public var key: String
    public var name: String
    public var documents: Int?
    public var licenses: [String]
    public var dataset: String?

    public init(key: String, name: String, documents: Int?, licenses: [String], dataset: String?) {
        self.key = key; self.name = name; self.documents = documents; self.licenses = licenses; self.dataset = dataset
    }
}

/// What an installed pack says about itself, for the "Licence and sources" view (licence audit, Dec 5; adam approved):
/// its name, licence, notice (meta.notice: source, authors, changes), sources and build date, read from the pack's own
/// meta table. `legal`: the pack holds law texts (not legal advice, may be out of date).
public struct PackLicence: Sendable, Equatable {
    public var id: String
    public var name: String
    public var license: String?
    public var notice: String?
    public var sources: [PackSourceEntry]
    /// The day it was built ("2026-12-02"), from meta.builtAt.
    public var builtAt: String?
    public var language: String?
    public var legal: Bool
    /// meta.disclaimer, when the builder wrote one (future packs); law packs carry theirs in the notice today.
    public var disclaimer: String?
    public var credits: Set<PackCredit>
    /// Credit lines the pack asks to show as they are (meta.credits, one per line).
    public var creditLines: [String]
}

public enum PackLicences {
    /// CC BY-SA 4.0's legal code: Wikipedia, Wikivoyage, Wikibooks, Appropedia.
    public static let ccBySa4 = "https://creativecommons.org/licenses/by-sa/4.0/"

    private static let licenceLinks: [(Rx, String)] = [
        (Rx("CC BY-SA 4\\.0", .caseInsensitive), ccBySa4),
        (Rx("CC BY-SA 3\\.0", .caseInsensitive), "https://creativecommons.org/licenses/by-sa/3.0/"),
        (Rx("CC BY 4\\.0", .caseInsensitive), "https://creativecommons.org/licenses/by/4.0/"),
        (Rx("CC BY-ND 3\\.0", .caseInsensitive), "https://creativecommons.org/licenses/by-nd/3.0/"),
        (Rx("CC0", .caseInsensitive), "https://creativecommons.org/publicdomain/zero/1.0/"),
    ]

    /// Keys of meta.sources that describe how the pack was built, not where its text comes from.
    private static let notSources: Set<String> = ["selection", "redirects", "pageviews", "days"]

    private static let names: [String: (en: String, pt: String)] = [
        "enwiki": ("English Wikipedia", "Wikipédia em inglês"),
        "ptwiki": ("Portuguese Wikipedia", "Wikipédia em português"),
        "enwikivoyage": ("Wikivoyage", "Wikivoyage"),
        "enwikibooks": ("Wikibooks", "Wikibooks"),
        "wikisource": ("Wikisource", "Wikisource"),
        "appropedia": ("Appropedia", "Appropedia"),
        "usgov": ("US government works", "Obras do governo dos EUA"),
        "lawtext": ("Official law texts", "Textos oficiais de leis"),
        "reference": ("Reference", "Referência"),
    ]

    private static let cdc = Rx("\\bCDC\\b|cdc\\.gov|Centers for Disease Control")
    private static let nlm = Rx("MedlinePlus|National Library of Medicine")

    /// The pack's meta table: a format-2 pack keeps it open, a format-1 pack is read here. Empty when it can't be read.
    public static func meta(_ pack: OpenPack) -> [String: String] {
        switch pack {
        case .format2(_, let wp): return wp.meta
        case .format1(_, let db):
            guard let rows = try? db.query("SELECT key, value FROM meta", { ($0.string(0) ?? "", $0.string(1) ?? "") }) else { return [:] }
            return Dictionary(rows, uniquingKeysWith: { $1 })
        }
    }

    public static func of(_ pack: OpenPack, pt: Bool = false) -> PackLicence { of(pack.id, meta: meta(pack), pt: pt) }

    public static func of(_ id: String, meta: [String: String], pt: Bool = false) -> PackLicence {
        var sources = Self.sources(meta["sources"], pt: pt)
        // A format-1 pack names its one source in plain text (meta.source).
        if let s = meta["source"], !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, sources.isEmpty {
            sources.append(PackSourceEntry(key: "source", name: s, documents: meta["articles"].flatMap { Int($0) }, licenses: [], dataset: nil))
        }
        let keys = Set(sources.map(\.key))
        let haystack = [meta["name"], meta["license"], meta["notice"], meta["source"], meta["credits"]].compactMap { $0 }.joined(separator: "\n")
            + sources.map { ($0.licenses + [$0.dataset].compactMap { $0 }).joined(separator: "\n") }.joined(separator: "\n")
        var credits = Set<PackCredit>()
        if keys.contains("enwiki") { credits.insert(.wikipediaEn) }
        if keys.contains("ptwiki") { credits.insert(.wikipediaPt) }
        if cdc.contains(haystack) { credits.insert(.cdc) }
        if nlm.contains(haystack) { credits.insert(.nlm) }
        func blankToNil(_ s: String?) -> String? { s.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } }
        func trimmedOrNil(_ s: String?) -> String? { s.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 } }
        return PackLicence(
            id: id,
            name: blankToNil(meta["name"]) ?? id,
            license: blankToNil(meta["license"]),
            notice: trimmedOrNil(meta["notice"]),
            sources: sources,
            builtAt: meta["builtAt"].map { String($0.prefix(10)) }.flatMap { $0.count == 10 ? $0 : nil },
            language: blankToNil(meta["language"]),
            legal: keys.contains("lawtext") || blankToNil(meta["disclaimer"]) != nil,
            disclaimer: trimmedOrNil(meta["disclaimer"]),
            credits: credits,
            creditLines: (meta["credits"] ?? "").components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        )
    }

    /// meta.sources' entries that are sources of text, by name; build inputs (selection, redirects, pageviews) left out.
    public static func sources(_ json: String?, pt: Bool = false) -> [PackSourceEntry] {
        guard let json, !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              case .object(let entries)? = OrderedJson.parse(json) else { return [] }
        return entries.compactMap { key, value -> PackSourceEntry? in
            guard !notSources.contains(key), case .object(let o) = value else { return nil }
            func field(_ k: String) -> OrderedJson? { o.first { $0.0 == k }?.1 }
            // JsonPrimitive.intOrNull: a number or a string that reads as an Int.
            func int(_ v: OrderedJson?) -> Int? { if case .primitive(let text, _)? = v { return Int(text) } else { return nil } }
            let count = field("documents").flatMap { int($0) } ?? (field("documents") == nil ? int(field("articles")) : nil)
            var licenses: [String] = []
            if case .object(let l)? = field("licenses") { licenses = l.map(\.0) }
            var dataset: String?
            if case .primitive(let text, true)? = field("dataset") { dataset = text }
            return PackSourceEntry(key: key, name: names[key].map { pt ? $0.pt : $0.en } ?? key, documents: count, licenses: licenses, dataset: dataset)
        }
    }

    /// The legal codes a licence string names ("CC BY-SA 4.0 (Wikipedia); CC BY 4.0" → both URLs), in order, once each.
    public static func licenceLinks(_ text: String?) -> [(name: String, url: String)] {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return licenceLinks.compactMap { re, url in re.find(text).map { (at: $0.start, name: $0.value, url: url) } }
            .enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map { (name: $0.element.name, url: $0.element.url) }
    }

    /// Every credit the installed packs ask for.
    public static func credits(_ packs: [PackLicence]) -> Set<PackCredit> { packs.reduce(into: Set<PackCredit>()) { $0.formUnion($1.credits) } }

    /// An answer cites a law text: one of its sources' lines is a pack's official text ("Official text — https://…",
    /// `Packs.sourceLine`). The chat then says once, under the sources, that it isn't legal advice.
    public static func citesLawText(_ sourceLines: [String?]) -> Bool {
        guard let label = Packs.sourceLabel[.lawtext] else { return false }
        let prefix = label + " \u{2014} "
        return sourceLines.contains { $0?.hasPrefix(prefix) == true }
    }
}

/// A JSON value that keeps the order of an object's keys (`JSONValue` is a dictionary): meta.sources lists its sources in
/// the order the builder wrote them, and About shows them that way. A primitive keeps its text and whether it was a string.
enum OrderedJson {
    case object([(String, OrderedJson)])
    case array([OrderedJson])
    case primitive(String, isString: Bool)

    static func parse(_ text: String) -> OrderedJson? {
        var p = Parser(chars: Array(text.unicodeScalars))
        p.skip()
        guard let v = p.value() else { return nil }
        p.skip()
        return p.i == p.chars.count ? v : nil
    }

    private struct Parser {
        var chars: [Unicode.Scalar]
        var i = 0

        init(chars: [Unicode.Scalar]) { self.chars = chars }

        mutating func skip() { while i < chars.count, " \t\n\r".unicodeScalars.contains(chars[i]) { i += 1 } }

        mutating func value() -> OrderedJson? {
            guard i < chars.count else { return nil }
            switch chars[i] {
            case "{":
                i += 1
                var out: [(String, OrderedJson)] = []
                skip()
                if i < chars.count, chars[i] == "}" { i += 1; return .object(out) }
                while true {
                    skip()
                    guard let k = string() else { return nil }
                    skip()
                    guard i < chars.count, chars[i] == ":" else { return nil }
                    i += 1
                    skip()
                    guard let v = value() else { return nil }
                    out.append((k, v))
                    skip()
                    guard i < chars.count else { return nil }
                    if chars[i] == "," { i += 1; continue }
                    if chars[i] == "}" { i += 1; return .object(out) }
                    return nil
                }
            case "[":
                i += 1
                var out: [OrderedJson] = []
                skip()
                if i < chars.count, chars[i] == "]" { i += 1; return .array(out) }
                while true {
                    skip()
                    guard let v = value() else { return nil }
                    out.append(v)
                    skip()
                    guard i < chars.count else { return nil }
                    if chars[i] == "," { i += 1; continue }
                    if chars[i] == "]" { i += 1; return .array(out) }
                    return nil
                }
            case "\"":
                return string().map { .primitive($0, isString: true) }
            default:
                let start = i
                while i < chars.count, !",]} \t\n\r".unicodeScalars.contains(chars[i]) { i += 1 }
                guard i > start else { return nil }
                let word = String(String.UnicodeScalarView(chars[start..<i]))
                let isNumber = Double(word) != nil && !["nan", "inf", "infinity"].contains(word.lowercased())
                guard isNumber || ["true", "false", "null"].contains(word) else { return nil }
                return .primitive(word, isString: false)
            }
        }

        /// A JSON string through the system parser, so escapes (\n, \uXXXX) read as everywhere else.
        mutating func string() -> String? {
            guard i < chars.count, chars[i] == "\"" else { return nil }
            let start = i
            i += 1
            while i < chars.count, chars[i] != "\"" { i += chars[i] == "\\" ? 2 : 1 }
            guard i < chars.count else { return nil }
            i += 1
            let raw = String(String.UnicodeScalarView(chars[start..<i]))
            guard let v = JSONValue(jsonString: raw), case .string(let s) = v else { return nil }
            return s
        }
    }
}
