import BoarCore
import BoarRouting
import Foundation

/// BOAR's knowledge about itself (android engine/rag `BoarPack.kt`, adam, 16 Nov; t9 0225, 0233): the BOAR Guide (one
/// passage per "## " section of each language's guide) and the BOAR FAQ written by Amandita, every language in one
/// built-in pack. Internal: not a knowledge pack the user sees, switches or deletes; never searched by Personal Files. Each
/// passage knows its language ("boar-<lang>-…"); its id carries a hash of its text, so an update replaces exactly what
/// changed. Adding a language later is adding its guide and FAQ text: nothing else changes.
public enum BoarPack {
    public struct Passage: Sendable, Equatable {
        public var id: String
        public var lang: String
        public var title: String
        public var source: String
        public var body: String
    }

    public struct BadFaq: Error, CustomStringConvertible {
        public var description: String
    }

    public static let prefix = "boar-"
    /// A section longer than this is split on its paragraphs: the search model reads 512 tokens.
    public static let maxChars = 1400

    private static let guideSource = ["en": "BOAR Guide", "pt": "Guia do BOAR"]

    // Java's `\s` is ASCII only (ICU's is Unicode): spelled out so the passages match Android's.
    private static let jws = "[ \\t\\n\\u000B\\f\\r]"
    private static let sections = Rx("(?m)^## ")
    private static let lineBreak = Rx("\\r\\n|\\n|\\r")
    private static let listMark = Rx("^\(jws)*[-*]\(jws)+")
    private static let link = Rx("\\[([^\\]]+)\\]\\([^)]+\\)")
    private static let blankRuns = Rx("\\n{3,}")
    private static let paragraphBreak = Rx("\\n\(jws)*\\n")

    /// The guide in `lang`: its "## " sections, each a passage titled "BOAR Guide · <section>".
    public static func guide(_ lang: String, markdown: String) -> [Passage] {
        let label = guideSource[lang] ?? "BOAR Guide"
        return sections.split(markdown).dropFirst().flatMap { sec -> [Passage] in
            // Kotlin substringBefore/After('\n') answer the whole string when there is no newline. By scalar, not Character:
            // a CRLF is one Character in Swift, so `firstIndex(of: "\n")` would miss it.
            let us = sec.unicodeScalars
            let nl = us.firstIndex(of: "\n")
            let heading = kotlinTrim(nl.map { String(us[..<$0]) } ?? sec)
            let body = plain(nl.map { String(us[us.index(after: $0)...]) } ?? sec)
            if heading.isEmpty || body.isEmpty { return [] }
            return parts(body).enumerated().map { i, b in
                passage(lang, "guide", heading + (i > 0 ? " (\(i + 1))" : ""), "\(label) · \(heading)", label, b)
            }
        }
    }

    /// The FAQ, every language it has: one passage per entry, the question as its title, the answer as its body.
    public static func faq(_ json: String) throws -> [Passage] {
        guard let root = JSONValue(jsonString: json)?.objectValue, let entries = root["entries"]?.arrayValue else { throw BadFaq(description: "no entries") }
        let sources = (root["source"]?.objectValue ?? [:]).compactMapValues { $0.stringValue }
        var out: [Passage] = []
        for e in entries {
            guard let o = e.objectValue else { throw BadFaq(description: "an entry is not an object") }
            // Each language is an object {q, a} under its code; "id" and "checked" are not languages. Kotlin keeps the file's
            // key order; a Swift dictionary has none, and the file lists en before pt, so the keys sort.
            for lang in o.keys.sorted() where lang.utf16.count == 2 && o[lang]?.objectValue != nil {
                guard let q = o[lang]?["q"]?.stringValue.map(kotlinTrim), let a = o[lang]?["a"]?.stringValue.map(kotlinTrim) else {
                    throw BadFaq(description: "\(lang) needs q and a")
                }
                let name = lang == "pt" ? "FAQ do BOAR" : "BOAR FAQ"
                out.append(passage(lang, "faq", q, "\(name) · \(q)", sources[lang] ?? name, "\(q)\n\(a)"))
            }
        }
        return out
    }

    public static func passages(guides: [String: String], faqJson: String?) throws -> [Passage] {
        // Kotlin maps keep insertion order; the languages sort here for a stable order.
        let g = guides.keys.sorted().flatMap { guide($0, markdown: guides[$0]!) }
        return g + (try faqJson.map(faq) ?? [])
    }

    private static func passage(_ lang: String, _ kind: String, _ key: String, _ title: String, _ source: String, _ body: String) -> Passage {
        let slug = String(SeedCorpus.slug(key).prefix(48))
        let hash = hex(javaHash(title + "\n" + body))
        return Passage(id: "\(prefix)\(lang)-\(kind)-\(slug)-\(hash)", lang: lang, title: title, source: source, body: body)
    }

    /// java.lang.String.hashCode: 31 * h + c over UTF-16 units, wrapping at 32 bits.
    static func javaHash(_ s: String) -> Int32 {
        var h: Int32 = 0
        for c in s.utf16 { h = h &* 31 &+ Int32(c) }
        return h
    }

    /// Integer.toHexString(h).padStart(8, '0'): the 32 bits, unsigned.
    private static func hex(_ h: Int32) -> String {
        let s = String(UInt32(bitPattern: h), radix: 16)
        return String(repeating: "0", count: max(0, 8 - s.count)) + s
    }

    /// Markdown to the plain text a passage holds: no list marks, no emphasis, no links' brackets.
    private static func plain(_ md: String) -> String {
        let lines = lineBreak.split(md).map { l -> String in
            var t = listMark.replace(l, with: "")
            t = t.replacingOccurrences(of: "**", with: "")
            t = link.replace(t) { $0.group(1) ?? "" }
            return kotlinTrimEnd(t)
        }
        return kotlinTrim(blankRuns.replace(lines.joined(separator: "\n"), with: "\n\n"))
    }

    private static func parts(_ body: String) -> [String] {
        if body.u16Count <= maxChars { return [body] }
        var out: [String] = []
        var cur = ""
        for p in paragraphBreak.split(body) {
            if !cur.isEmpty && cur.u16Count + p.u16Count > maxChars { out.append(kotlinTrim(cur)); cur = "" }
            cur += p + "\n\n"
        }
        if !kotlinTrim(cur).isEmpty { out.append(kotlinTrim(cur)) }
        return out
    }

    private static let boarSource = Rx("^(?:BOAR Guide|Guia do BOAR|BOAR FAQ|FAQ do BOAR)(?:$|,)")

    /// A source label BoarPack writes ("BOAR Guide", "FAQ do BOAR, escrito pela Amandita").
    public static func isBoarSource(_ source: String) -> Bool { boarSource.contains(kotlinTrim(source)) }

    /// The passage's language, from its id.
    public static func langOf(_ chunkId: String) -> String? {
        guard chunkId.hasPrefix(prefix) else { return nil }
        let rest = chunkId.dropFirst(prefix.count)
        return rest.firstIndex(of: "-").map { String(rest[..<$0]) } ?? String(rest)
    }

    /// A question about BOAR itself, EN or PT (t9 0225 item 3): BOAR named, the app itself, or a feature only BOAR has a
    /// name for. Generic words alone ("models", "offline", "battery") don't count: "models of the atom" isn't about BOAR.
    public static func aboutBoar(_ query: String) -> Bool {
        boar.contains(query) || app.contains(query) || feature.contains(query) || pin.contains(query) || selfQuestion(query)
    }

    /// A question to BOAR about itself or about turning its plugins on ("richer about replies"): its sources always start
    /// with the guide's "What BOAR is" and "Plugins" (`forSelfQuestion`), so "What can you do?" can say it draws, makes
    /// PDFs and where the plugins' switch is.
    public static func selfQuestion(_ query: String) -> Bool { SmallTalk.aboutSelf(query) || pluginsOn.contains(query) }

    /// Searches BOAR's passages even when the task type skips the search ("Who are you?" is a conversation).
    public static func searchesAnyway(_ query: String) -> Bool { selfQuestion(query) }

    // The whole question, or one naming BOAR: "How do I turn on plugins in WordPress?" is about WordPress.
    private static let pluginsOn = Rx(
        b + #"(?:turn on (?:the )?plugins|turn (?:the )?plugins on|enable (?:the )?plugins|ligar (?:os )?plugins|ativar (?:os )?plugins|ligo (?:os )?plugins|ativo (?:os )?plugins)(?:\s+(?:in|on|no|do|em)\s+(?:the\s+|o\s+)?(?:boar|this app|the app|o app|o aplicativo))?\s*[?.!]?\s*\z"#,
        .caseInsensitive
    )

    /// `aboutBoar`, and also a question that asks the assistant about itself without naming BOAR ("what can you do?",
    /// "how do I change the model?", "what are plugins?", "how do I add my files?"). For an edition whose own guide is the
    /// only place such an answer is right: left off, those questions go to the library like any other.
    public static func aboutBoar(_ query: String, selfQuestions: Bool) -> Bool {
        aboutBoar(query) || (selfQuestions && selfAsk.contains(query))
    }

    /// The whole question has to be one of these asks, give or take a lead-in ("how do I", "como eu") and a closing word
    /// ("for me", "aqui"): the same words inside a health or everyday question ("what do you do if you get stung by a bee?",
    /// "how to select a model in linear regression", "baixar modelo de procuração") stay with the library.
    private static let selfAsk = Rx(
        #"^\W*(?:(?:hey|hi|ok|so|and|please|oi|ol[áa]|e|ent[ãa]o|por favor)\W+)?"#
            + #"(?:(?:how (?:do|can|could|should) (?:i|we)|how to|can (?:i|we|you)|could (?:i|you)|where (?:do|can) (?:i|we)|is it possible to"#
            + #"|i (?:want|need) to|i'd like to|help me|como(?: eu| que| se| a gente)?(?: fa[çc]o (?:para|pra))?|como (?:posso|consigo)"#
            + #"|d[áa] (?:pra|para)|(?:eu )?(?:posso|consigo|quero)|onde(?: eu)?|me ajuda a) )?"#
            + "(?:"
            + #"what (?:can|could|do|are) you (?:do|know how to do|able to do|good at|offer|have)"#
            + #"|what (?:can|does) (?:it|this) do"#
            + #"|(?:change|switch|swap|pick|choose|select|download|install|get) (?:the |a |another |a different |your |my |other |more |new )?(?:answer )?models?"#
            + #"|what (?:are|is) (?:a )?(?:plugins?|instant answers?)"#
            + #"|(?:open|find|change) (?:the )?settings|where (?:are|is) (?:the )?settings"#
            + #"|(?:add|import|upload|open|use|read) (?:my|our) (?:own )?(?:files?|documents?|pdfs?)"#
            + #"|o que (?:voc[êe]|vc|tu) (?:sabe|pode|consegue) fazer"#
            + #"|o que (?:ele|isso|esse app) faz"#
            + #"|(?:troc|mud|alter|escolh|baix|instal|peg)\p{L}* (?:o |os |de |um |outro |outros |seu |meu |mais )?modelos?"#
            + #"|o que (?:s[ãa]o|[ée]) (?:os |um )?plugins?"#
            + #"|(?:adicion|import|envi|sub|carreg|abr|us|le)\p{L}* (?:meus|minhas) (?:pr[óo]prios )?(?:arquivos|documentos|pdfs?)"#
            + #"|(?:onde (?:ficam|est[ãa]o)|(?:abr|ach|encontr|mud)\p{L}*) (?:as )?configura[çc][õo]es"#
            + ")"
            + #"(?: (?:for me|here|now|please|again|in (?:the|this) app|on (?:my|the|this) (?:phone|iphone)|por mim|pra mim|para mim|aqui|agora|no app|no celular|no iphone))?\W*$"#,
        .caseInsensitive
    )

    private static let b = #"(?<![\p{L}\p{N}_])"#
    private static let e = #"(?![\p{L}\p{N}_])"#
    // Kotlin's IGNORE_CASE also sets UNICODE_CASE; ICU's case-insensitive match is Unicode.
    private static let boar = Rx(b + #"\$?boar"# + e, .caseInsensitive)
    private static let app = Rx(
        b + "(?:this app|the app|this application|o app|este app|esse app|o aplicativo|este aplicativo|esse aplicativo)" + e, .caseInsensitive
    )
    private static let feature = Rx(
        b + "(?:local files|arquivos locais|personal files|deep research|pesquisa profunda|knowledge packs?|pacotes? de conhecimento|boar labs|answer styles?|estilos? de resposta|model catalog|cat[áa]logo de modelos|boarverse|boar avatars?|starter profile|perfil iniciante|succinct & direct|thorough & detailed|sucinto e direto|completo e detalhado|my data|meus dados|telemetry|telemetria|advanced settings|configura[çc][õo]es avan[çc]adas|device setup|ajustes do aparelho)"
            + e,
        .caseInsensitive
    )
    /// The app's PIN, written as such (not "pin a message").
    private static let pin = Rx(b + "(?:PIN|pin lock|pin code|bloqueio por pin|c[óo]digo pin)" + e)

    /// The floor for a BOAR passage: the semantic search's, not the answer gate's 0.7 (a PT question reads PT text lower).
    /// bge-small's; another search model passes its own (`SearchModelFloors.minSemanticSimilarity`).
    public static let minSimilarity = RagPure.minSemanticSimilarity

    /// BOAR's passages for a question in `lang` (t9 0233): the question's language first when it has a good one (at or
    /// above `minSimilarity`); otherwise the other language's, which the answer still uses in the question's language.
    public static func rank(_ hits: [Chunk], lang: String, minSimilarity: Double = BoarPack.minSimilarity) -> [Chunk] {
        let good = hits.filter { ($0.similarity ?? 0.0) >= minSimilarity }.stableSorted { ($0.similarity ?? 0.0) > ($1.similarity ?? 0.0) }
        let own = good.filter { langOf($0.chunkId) == lang }
        let other = good.filter { langOf($0.chunkId) != lang }
        return own.isEmpty ? other : own + other
    }

    /// The guide sections a self-question always reads, by language: what BOAR is, then its plugins.
    private static let selfSections: [String: [String]] = [
        "en": ["What BOAR is", "The plugins", "Plugins"], "pt": ["O que é o BOAR", "Os plugins", "Plugins"],
    ]

    /// BOAR's passages for a `selfQuestion`: "What BOAR is", "The plugins" (each part) and "Plugins" in `lang` first, then
    /// `rank`'s best others, `max` in all.
    public static func forSelfQuestion(_ hits: [Chunk], lang: String, max: Int, minSimilarity: Double = BoarPack.minSimilarity) -> [Chunk] {
        // A long section comes in parts ("The plugins (2)"): each part counts, so the plugin that draws (Designer) is in.
        var seen = Set<String>()
        var pinned: [Chunk] = []
        for h in selfSections[lang] ?? [] {
            let part = Rx(" · " + NSRegularExpression.escapedPattern(for: h) + #" \(\d+\)$"#)
            let found = hits.filter { langOf($0.chunkId) == lang && ($0.title.hasSuffix(" · " + h) || part.contains($0.title)) }
                .sorted { $0.title.utf16.lexicographicallyPrecedes($1.title.utf16) }
            for c in found where seen.insert(c.chunkId).inserted { pinned.append(c) }
        }
        let rest = rank(hits, lang: lang, minSimilarity: minSimilarity).filter { !seen.contains($0.chunkId) }
        return Array((pinned + rest).prefix(Swift.max(0, max)))
    }
}
