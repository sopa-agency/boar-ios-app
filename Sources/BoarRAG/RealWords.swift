import Foundation

/// Real words that aren't names, for `NothingRelevant` (nr-lexicon, Dec 5 2026). The rule declines a question with a word
/// no installed pack has, and real words fall into that too: a first-person verb ("cozinhei", "instalo"), a diminutive
/// ("barriguinha"), a prefixed or informal English word ("unclog", "hubby", "decaf"), a chat word ("obg", "nope").
/// On 75 answerable questions with such a word (files/nr-lexicon-20261205: 34 EN, 41 PT on the PT core and the full PT
/// pack), the shipped rule took the sources from 70 of 116; with this, 17. Held-out catches stay 31 of 51, tuning 54 of 74
/// (was 56: "instalo" in a question about an invented plugin is a real word), answerable and typo declines unchanged.
///
/// A word is real when it isn't written as a name (capitalised mid-sentence, a digit, a capital inside) and:
/// - Portuguese: an inflection the packs know the word of. Its ending names its conjugation ("-ei", "-ou", "-aríamos":
///   -ar; "-eu": -er; "-iu": -ir; "-o", "-a", "-e": any), and the pack has the infinitive or a sibling form (participle,
///   gerund, 3rd person, "-ção", "-mento"); "gu"/"qu" before e go back to g/c (refoguei, descasquei). The pluperfect
///   ("-ara", "Vantara") isn't read. A diminutive ("-inho", "-zinha"), a plural, "-eira" (composteira) or "-mente" goes
///   back to its word. Checked against the installed packs themselves, so no Portuguese word list ships.
/// - English: in `inEnglishList` (12dicts 3of6all, public domain, only the words the English core has in at most 5
///   passages: 10,931), or a prefix (un-, re-, de-, over-, under-, e-, self-...) or a final -y on a word the packs have.
/// - Either language: a chat word (`CHAT`).
/// Brand names and new compounds stay unknown (Roomba, Thermomix, powerbank, airfryer): a dictionary can't tell them from
/// an invented name, and splitting compounds lost real catches (HomeHub, Eiffelberg).
///
/// Port of RealWords.kt.
enum RealWords {
    /// Chat spellings and abbreviations, EN and PT.
    static let CHAT: Set<String> = Set((
        "obg obgd obgda blz vc vcs tb tbm pq oq kd pfv pf msg hj qdo qnd cmg ctg mt mto mta td tds flw vlw kkk "
            + "kkkk rs rsrs aff thx pls plz btw lol omg idk imo tbh ty np wassup sup nope yep yup yeah gonna wanna gotta kinda sorta "
            + "dunno lemme gimme"
    ).split(separator: " ", omittingEmptySubsequences: false).map(String.init))

    private static let words = Rx("[\\p{L}\\p{N}]+")
    private static let sentenceStart: Set<UInt16> = Set(".?!:\"\u{201C}(".utf16)
    private static let quotes: Set<UInt16> = Set("'\u{2018}\u{00AB}".utf16)

    private static func isWhitespace(_ u: UInt16) -> Bool {
        UnicodeScalar(u).map { $0.properties.isWhitespace } ?? false
    }

    /// `before` ends with an opening quote: ' or ‘ or « at the start or after a space or a sentence start (not O'Neill's).
    private static func openingQuote(_ before: String) -> Bool {
        let b = Array(before.utf16)
        guard let last = b.last, quotes.contains(last) else { return false }
        let prev = kotlinTrimEnd(before.u16DropLast(1))
        return prev.isEmpty || isWhitespace(b[b.count - 2]) || sentenceStart.contains(prev.utf16.last!)
    }

    /// `word` (lower case) appears in `query` written as a name: capitalised and not first in its sentence, or with a
    /// digit or an inner capital.
    static func nameLike(_ query: String, _ word: String) -> Bool {
        for m in words.all(query) {
            let w = m.value
            if w.lowercased() != word { continue }
            if w.unicodeScalars.contains(where: { $0.properties.generalCategory == .decimalNumber }) || w.dropFirst().contains(where: { $0.isUppercase }) { return true }
            let before = kotlinTrimEnd(query.u16Sub(0, m.start))
            if w.first!.isUppercase, let last = before.utf16.last, !sentenceStart.contains(last), !openingQuote(before) { return true }
        }
        return false
    }

    /// `word` (lower case, as the question has it) is a real word of `lang` ("pt", else English) and not written as a name
    /// in `query`. `hasAny`: some installed pack has one of the words given.
    static func known(_ word: String, _ query: String, _ lang: String?, _ hasAny: ([String]) -> Bool) -> Bool {
        if word.isEmpty || !word.allSatisfy({ $0.isLetter }) || nameLike(query, word) { return false }
        if CHAT.contains(word) { return true }
        if lang == "pt" {
            let c = ptCandidates(word)
            return !c.isEmpty && hasAny(c)
        }
        if inEnglishList(word) { return true }
        let c = enCandidates(word)
        return !c.isEmpty && hasAny(c)
    }

    // MARK: Portuguese

    /// Verb endings (accents as written, so "-ará" is the future and "-ara" the pluperfect, left out) and their conjugations.
    private static let verb: [String: [Character]] = {
        var m: [String: [Character]] = [:]
        func add(_ classes: String, _ endings: String) {
            for e in endings.split(separator: " ").map(String.init) {
                var set = m[e] ?? []
                for c in classes where !set.contains(c) { set.append(c) }
                m[e] = set
            }
        }
        add("a", "ei aste ou astes aram ava avas ávamos áveis avam arei arás ará aremos areis arão aria arias aríamos aríeis ariam "
            + "asse asses ássemos ásseis assem armos arem ando ado ada ados adas ar")
        add("e", "eu este estes eram erei erás erá eremos ereis erão eria erias eríamos eríeis eriam esse esses êssemos êsseis essem "
            + "ermos erem endo er")
        add("i", "i iste iu istes iram irei irás irá iremos ireis irão iria irias iríamos iríeis iriam isse isses íssemos ísseis issem "
            + "irmos irem indo ir")
        add("ei", "ia ias íamos íeis iam ido ida idos idas")
        add("aei", "o as a am es e em amos emos imos ais eis is")
        return m
    }()
    private static let verbEndings: [String] = verb.keys.sorted { ($0.utf16.count, $1) > ($1.utf16.count, $0) }

    /// The forms a verb of each conjugation is looked up by: infinitive, participle, gerund, 3rd person, nouns.
    private static let forms: [Character: [String]] = [
        "a": ["ar", "ado", "ada", "ando", "ou", "a", "e", "acao", "amento"],
        "e": ["er", "ido", "ida", "endo", "eu", "e", "imento"],
        "i": ["ir", "ido", "ida", "indo", "iu", "e", "imento"],
    ]
    private static let diminutive = ["zinhos", "zinhas", "zinho", "zinha", "inhos", "inhas", "inho", "inha", "itos", "itas", "ito", "ita"]
    private static let nounEndings = ["o", "a", "e", "", "os", "as", "es"]
    private static let plural: [(String, String)] = [
        ("oes", "ao"), ("aes", "ao"), ("aos", "ao"), ("ais", "al"), ("eis", "el"), ("eis", "il"), ("ois", "ol"),
        ("uis", "ul"), ("ns", "m"), ("es", ""), ("s", ""),
    ]
    private static let minStem = 3

    /// "gu" and "qu" before e or i are g and c (refoguei, descasquei); j can be g (fujo, fugir); c can be qu.
    private static func respell(_ stem: String) -> [String] {
        var out = [stem]
        func add(_ s: String) { if !out.contains(s) { out.append(s) } }
        if stem.u16EndsWith("gu") { add(stem.u16DropLast(2) + "g") }
        if stem.u16EndsWith("qu") { add(stem.u16DropLast(2) + "c") }
        if stem.u16EndsWith("j") { add(stem.u16DropLast(1) + "g") }
        if stem.u16EndsWith("c") { add(stem.u16DropLast(1) + "qu") }
        return out
    }

    /// The words (folded) a Portuguese `word` may be a form of: its verb's forms, the word under a diminutive or a plural.
    static func ptCandidates(_ word: String) -> [String] {
        let s = word.lowercased()
        let w = NothingRelevant.fold(s)
        var out: [String] = []
        var seen = Set<String>()
        func put(_ x: String) { if seen.insert(x).inserted { out.append(x) } }
        for e in verbEndings {
            if !s.u16EndsWith(e) || s.u16Count - e.u16Count < minStem { continue }
            for stem in respell(NothingRelevant.fold(s.u16DropLast(e.u16Count))) {
                for c in verb[e]! { for f in forms[c]! { put(stem + f) } }
            }
        }
        for e in diminutive {
            if !w.u16EndsWith(e) || w.u16Count - e.u16Count < minStem { continue }
            for stem in respell(w.u16DropLast(e.u16Count)) { for n in nounEndings { put(stem + n) } }
        }
        for (a, b) in plural where w.u16EndsWith(a) && w.u16Count - a.u16Count >= minStem { put(w.u16DropLast(a.u16Count) + b) }
        for e in ["eira", "eiro", "eiras", "eiros"] where w.u16EndsWith(e) && w.u16Count - e.u16Count >= 4 {
            for x in ["o", "a", "ar", "agem"] { put(w.u16DropLast(e.u16Count) + x) }
        }
        if w.u16EndsWith("mente") && w.u16Count > 8 { put(w.u16DropLast(5)) }
        return out.filter { $0 != w && $0.u16Count >= 3 }
    }

    // MARK: English

    private static let prefixes = [
        "un", "re", "de", "dis", "mis", "non", "over", "under", "out", "pre", "anti", "e", "self", "super",
        "semi", "multi", "mini", "micro", "co", "sub", "inter", "ultra",
    ]

    /// The words an English `word` may be built on: without a prefix (4+ letters left), without a final -y.
    static func enCandidates(_ word: String) -> [String] {
        let w = NothingRelevant.fold(word.lowercased())
        var out: [String] = []
        for p in prefixes where w.u16StartsWith(p, at: 0) && w.u16Count - p.u16Count >= 4 {
            let x = w.u16Sub(from: p.u16Count)
            if !out.contains(x) { out.append(x) }
        }
        if w.u16EndsWith("y") && w.u16Count >= 6 {
            let x = w.u16DropLast(1)
            if !out.contains(x) { out.append(x) }
        }
        return out
    }

    /// Lower-case English words the English core rarely or never has (resource en-words.txt; Android builds it with
    /// scripts/build-en-words.mjs, which this port doesn't carry).
    private static let english: Set<String> = {
        guard let url = Bundle.module.url(forResource: "en-words", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        var set = Set<String>()
        text.enumerateLines { line, _ in
            let t = kotlinTrim(line)
            if !t.isEmpty && !t.hasPrefix("#") { set.insert(t) }
        }
        return set
    }()

    static func inEnglishList(_ word: String) -> Bool { english.contains(word.lowercased()) }
}
