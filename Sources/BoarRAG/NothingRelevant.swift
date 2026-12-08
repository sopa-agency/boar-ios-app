import Foundation
import os
import BoarRouting

/// "Nothing relevant found" (measure/nothing-relevant, Dec 5 2026). When the library doesn't hold the answer the search
/// still sends the closest look-alike: "Glamsterdam" got Amsterdam and The Hague, "Madagastar" Madura, a made-up
/// antibiotic azithromycin, and a 1.7B then answered from them with confidence. Cosine floors can't stop these (an
/// unrelated question's best passage sits at 0.79 to 0.88, a right article's at 0.82 to 0.95), but their words can:
/// the question names something no passage of any installed pack has.
///
/// The rule: a question word that no passage of any installed format-2 pack contains (FTS5's own term, so stemmed and
/// without accents; a number alone doesn't count), and that nothing in the passages the search returns spells closely
/// (same first letter, at most 1 edit for 4 to 5 letters, 2 from 6: "Newtonn", "Garrinxa", "Pesoa" are typos, not
/// new names), means nothing relevant was found: the search returns no passages and the answer gets `note`.
///
/// Measured on the desktop (files/nothing-relevant-20261205), Encyclopedia cores EN/PT and the full Portuguese pack,
/// V24 on: held-out, 31 of 51 not-in-pack questions caught (today's floors: 11), 0 of 120 answerable questions declined;
/// tuning sets 56 of 74 and 0 of 83; 40 answerable questions with a typo in the key name: 3 declined, none of which had
/// its facts in the prompt. It misses look-alikes one typo away from a real name (Corollix, Kilimanjira, Tordesilhanas)
/// and personal questions in ordinary words ("What is my bank account balance?").
///
/// Only where it was measured: a pack in the question's language (an English pack doesn't know Portuguese words), and
/// at least `MIN_ARTICLES` articles in that language (a 1,000-article pack lacks ordinary words). Not in Personal Files,
/// not for questions about BOAR (Retriever keeps those paths as they were).
///
/// Port of NothingRelevant.kt.
public enum NothingRelevant {
    private static let switches = OSAllocatedUnfairLock(initialState: Switches())
    private struct Switches { var enabled = true, healthSafe = true, lookAlikes = true, realWords = true }

    /// The switch, read by Retriever (the decline) and the answer paths (the note). Off: search and prompt as before.
    public static var enabled: Bool {
        get { switches.withLock { $0.enabled } }
        set { switches.withLock { $0.enabled = newValue } }
    }

    /// The question's language's packs must hold this many articles (the Encyclopedia cores: about 49 K).
    public static let MIN_ARTICLES: Int64 = 10_000

    /// In the system message where the context instruction goes when there are no sources.
    public static let NOTE_EN = "The offline library has nothing on this question. Say so first, in one sentence. "
        + "Then answer briefly from general knowledge only if you are sure, without specific figures or names you're unsure of."
    public static let NOTE_PT = "A biblioteca offline não tem nada sobre esta pergunta. Diga isso primeiro, em uma frase. "
        + "Depois, só se tiver certeza, responda brevemente com conhecimento geral, sem números ou nomes de que não tenha certeza."

    public static func note(_ lang: AnswerLanguage.Lang, health: Bool = false) -> String {
        if health { return lang == .pt ? HEALTH_NOTE_PT : HEALTH_NOTE_EN }
        return lang == .pt ? NOTE_PT : NOTE_EN
    }

    /// Next to the question, after the style reminder. A 1.7B ignored the system note alone (15 of 30 caught questions
    /// still asserted specifics, as with the look-alike sources); with the unknown word named here, 3 of 30.
    public static let USER_EN = "(The offline library has nothing on this. If you don't know it for certain, say you don't know. Never invent names, numbers or dates.)"
    public static let USER_PT = "(A biblioteca offline não tem nada sobre isto. Se não souber com certeza, diga que não sabe. Nunca invente nomes, números ou datas.)"
    /// `USER_EN` naming the words the library doesn't have ({w}: “Glamsterveld”).
    public static let WORD_EN = "(The offline library has nothing on {w}: it may not exist, or be misspelled. If you don't know it for certain, say you don't know. Never invent names, numbers or dates.)"
    public static let WORD_PT = "(A biblioteca offline não tem nada sobre {w}: pode não existir ou estar escrito errado. Se não souber com certeza, diga que não sabe. Nunca invente nomes, números ou datas.)"

    /// The line next to the question: naming `words` when the search declined for them, else the plain one; `health`: the first-aid wording.
    public static func userNote(_ lang: AnswerLanguage.Lang, _ words: [String], health: Bool = false) -> String {
        let pt = lang == .pt
        if words.isEmpty { return health ? (pt ? HEALTH_USER_PT : HEALTH_USER_EN) : (pt ? USER_PT : USER_EN) }
        let line = health ? (pt ? HEALTH_WORD_PT : HEALTH_WORD_EN) : (pt ? WORD_PT : WORD_EN)
        return line.replacingOccurrences(of: "{w}", with: words.map { "\u{201C}\($0)\u{201D}" }.joined(separator: " / "))
    }

    /// Health and first aid (health-check-20261205): "say you don't know" made the 1.7B hedge on first aid it knew, and drop
    /// or contradict the step that matters: "Do not apply any cold or hot substances" on a scald, "do not apply any local
    /// treatment, as it can worsen the situation" on a box jellyfish, the Portuguese line echoed back as the whole answer
    /// ("A biblioteca offline não tem nada sobre isto…") on a tick and a broken arm. On these questions the note asks
    /// instead for well-established first-aid guidance and medical help, and still forbids invented names, numbers and
    /// doses; a declined word is still named as possibly not existing ("amoxiphenol"). Off: the plain note, as before.
    public static var healthSafe: Bool {
        get { switches.withLock { $0.healthSafe } }
        set { switches.withLock { $0.healthSafe = newValue } }
    }

    public static let HEALTH_NOTE_EN = "The offline library has nothing on this question. If well-established first-aid or health guidance applies, "
        + "give it plainly and say when to get medical help. Don't invent figures, doses or names."
    public static let HEALTH_NOTE_PT = "A biblioteca offline não tem nada sobre esta pergunta. Se houver orientação de primeiros socorros ou de saúde bem estabelecida, "
        + "dê essa orientação com clareza e diga quando procurar ajuda médica. Não invente números, doses ou nomes."
    public static let HEALTH_USER_EN = "(The offline library has nothing on this. If well-established first-aid guidance applies, give it, and say to seek medical help. Never invent names, numbers or doses.)"
    public static let HEALTH_USER_PT = "(A biblioteca offline não tem nada sobre isto. Se houver orientação de primeiros socorros bem estabelecida, dê essa orientação e diga para procurar ajuda médica. Nunca invente nomes, números ou doses.)"
    public static let HEALTH_WORD_EN = "(The offline library has nothing on {w}: it may not exist, or be misspelled. If you don't know it for certain, say you don't know; never invent names, numbers or doses. If well-established first-aid guidance applies, give it, and say to seek medical help.)"
    public static let HEALTH_WORD_PT = "(A biblioteca offline não tem nada sobre {w}: pode não existir ou estar escrito errado. Se não souber com certeza, diga que não sabe; nunca invente nomes, números ou doses. Se houver orientação de primeiros socorros bem estabelecida, dê essa orientação e diga para procurar ajuda médica.)"

    /// Health words in English and Portuguese, on the question folded (`fold`): the health route (QueryContext) misses
    /// a tick, an electric shock, bleach, a sprain, dehydration, an invented antibiotic. Route or words: 70 of 82 health
    /// questions found, 0 false alarms, on the health set, the EN 60 / PT 30 bench and the 70 not-in-pack questions.
    static let HEALTH_WORDS = Rx("(?<![a-z])(first aid|bit(e|es|ten)|stings?|stung|burn(ed|t|s)?|scald[a-zA-Z0-9_]*|bleed[a-zA-Z0-9_]*|wounds?|chok[a-zA-Z0-9_]+|poison[a-zA-Z0-9_]*|swallow[a-zA-Z0-9_]*|overdose[a-zA-Z0-9_]*|dose|doses|dosage|fever|faint[a-zA-Z0-9_]*|unconscious|seizures?|fractur[a-zA-Z0-9_]*|broken? ([a-zA-Z0-9_]+ )?(arm|leg|wrist|ankle|bone)|sprain[a-zA-Z0-9_]*|twisted|swollen|electric shock|electrocut[a-zA-Z0-9_]*|ticks?|sunburn[a-zA-Z0-9_]*|dehydrat[a-zA-Z0-9_]*|diarrh[a-zA-Z0-9_]*|vomit[a-zA-Z0-9_]*|allerg[a-zA-Z0-9_]*|rash|injur[a-zA-Z0-9_]*|medicines?|medications?|antibiotics?|paracetamol|acetaminophen|ibuprofen|aspirin|pills?|rehydration|frostbite|hypotherm[a-zA-Z0-9_]*|heat ?stroke|cpr|snake ?bites?|jellyfish|nosebleeds?|heart attack|chest pain|symptoms?|primeiros socorros|picad[a-zA-Z0-9_]*|mordid[a-zA-Z0-9_]*|mordeu|queimad[a-zA-Z0-9_]*|queimou|queimei|sangr[a-zA-Z0-9_]*|ferid[a-zA-Z0-9_]*|engasg[a-zA-Z0-9_]*|envenen[a-zA-Z0-9_]*|intoxica[a-zA-Z0-9_]*|engoliu|engoli|bebeu|febre|desmai[a-zA-Z0-9_]*|convuls[a-zA-Z0-9_]*|fratur[a-zA-Z0-9_]*|quebr(ou|ei) (o|a) (braco|perna|pulso|osso|tornozelo)|torci|inchad[a-zA-Z0-9_]*|choque eletrico|carrapatos?|desidrat[a-zA-Z0-9_]*|diarreia|vomit[a-zA-Z0-9_]*|alergi[a-zA-Z0-9_]*|remedios?|medicamentos?|comprimidos?|antibioticos?|dipirona|ibuprofeno|soro caseiro|reidrata[a-zA-Z0-9_]*|hipotermia|insolacao|rcp|massagem cardiaca|agua-viva|escorpi[a-zA-Z0-9_]*|avc|infarto|dor no peito|sintomas?|agua sanitaria|produto de limpeza)(?![a-z])")

    /// A health or first-aid question: the app's health route, or a word of `HEALTH_WORDS`.
    public static func isHealth(_ question: String) -> Bool {
        QueryContext.isHealthQuestion(question) || HEALTH_WORDS.contains(fold(question))
    }

    /// The note on `question` takes the first-aid wording: `healthSafe` on, and `isHealth` or the meaning of the text the
    /// search ran with (`searched`; HealthMeaning, from the vector the search already had), which also overrules the
    /// route and the words when it reads clearly as not health (`HealthMeaning.gated`).
    public static func healthNote(_ question: String, searched: String? = nil) -> Bool {
        healthSafe && HealthMeaning.gated(searched ?? question, byWords: isHealth(question))
    }

    /// Questions the search declined lately, with the words it couldn't find, for the answer's note (a few kept).
    private static let declined = OSAllocatedUnfairLock(initialState: [(String, [String])]())

    public static func remember(_ query: String, _ words: [String]) {
        declined.withLock { d in
            d.removeAll { $0.0 == query }
            d.append((query, words))
            if d.count > 8 { d.removeFirst() }
        }
    }

    /// The words the search couldn't find for `query` (as the question spells them), or none.
    public static func declinedWords(_ query: String) -> [String] {
        declined.withLock { d in
            guard let i = d.firstIndex(where: { $0.0 == query }) else { return [] }
            let e = d.remove(at: i)
            d.append(e)
            return e.1
        }
    }

    /// The question's own spelling of each unknown term (a stem without accents): the word that is the term, else the
    /// first that starts with it, else the first that starts like it (a stem's last letter changed: "zorbli", Zorbly).
    /// Exact words are reserved first; a word already named for another term isn't taken again ("Zorblatta" and "Zorblattb" stay two words).
    public static func questionWords(_ query: String, _ terms: [String]) -> [String] {
        let words = distinct(wordsRx.all(query).map(\.value))
        // Exact spellings first, so a shorter term's prefix match can't take a word that is another term exactly.
        let exact: [String?] = terms.map { t in words.first { fold($0) == t } }
        var taken = Set(exact.compactMap { $0 })
        var out: [String] = []
        for (i, t) in terms.enumerated() {
            if let e = exact[i] { out.append(e); continue }
            let free = words.filter { !taken.contains($0) }
            let stem = t.u16Take(max(3, t.u16Count - 1))
            if let w = free.first(where: { fold($0).u16StartsWith(t, at: 0) }) ?? free.first(where: { fold($0).u16StartsWith(stem, at: 0) }) {
                taken.insert(w)
                out.append(w)
            } else {
                out.append(t)
            }
        }
        return distinct(out)
    }

    private static func distinct(_ xs: [String]) -> [String] {
        var seen = Set<String>()
        return xs.filter { seen.insert($0).inserted }
    }

    /// Look-alikes (nr-lexicon, adam: "take the +6"): a passage word within the tolerance counts as the question word's
    /// spelling only when the edits between them are ones people make (`humanDistance`). Madagastar (t for c), Amazonária
    /// (an extra "ar"), Tordesilhanas (an extra "na") aren't typos of the real names. Held-out catches 31 to 37 of 51; the
    /// typo control 3 to 4 of 40 declined (Garrinxa on the full pack, whose sources had Garrincho), generated typos 28 to
    /// 30 of 138, none of the new ones with the gold article in its sources. Look-alikes that change only vowels
    /// (Kilimanjira, Lesothia) still pass. Off: any spelling within the tolerance is a typo, as first shipped.
    public static var lookAlikes: Bool {
        get { switches.withLock { $0.lookAlikes } }
        set { switches.withLock { $0.lookAlikes = newValue } }
    }

    /// The real-words check (RealWords) inside the rule; off: the rule as first shipped (b669ceb6).
    public static var realWords: Bool {
        get { switches.withLock { $0.realWords } }
        set { switches.withLock { $0.realWords = newValue } }
    }

    private static let VOWELS = Set("aeiouy".utf16)
    private static let PHONETIC: Set<[UInt16]> = {
        var s = Set<[UInt16]>()
        for p in ["ck", "cs", "sz", "gj", "vw", "iy", "mn", "cq", "kq", "cx"] {
            let u = Array(p.utf16)
            s.insert([u[0], u[1]]); s.insert([u[1], u[0]])
        }
        return s
    }()
    private static let KEY_AT: [UInt16: (Int, Int)] = {
        var m: [UInt16: (Int, Int)] = [:]
        for (r, row) in ["qwertyuiop", "asdfghjkl", "zxcvbnm"].enumerated() {
            for (c, ch) in row.utf16.enumerated() { m[ch] = (r, c) }
        }
        return m
    }()
    private static let NO = 99
    private static let H: UInt16 = 0x68

    /// Keys next to each other on a QWERTY keyboard (rows taken as aligned).
    private static func neighbours(_ a: UInt16, _ b: UInt16) -> Bool {
        guard let (r1, c1) = KEY_AT[a], let (r2, c2) = KEY_AT[b] else { return false }
        return a != b && abs(r1 - r2) <= 1 && abs(c1 - c2) <= 1
    }

    /// The question's `u` where the word has `p`: a vowel for a vowel, a phonetic pair, a neighbouring key.
    private static func swapCost(_ u: UInt16, _ p: UInt16) -> Int {
        if u == p { return 0 }
        if VOWELS.contains(u) && VOWELS.contains(p) { return 1 }
        if PHONETIC.contains([u, p]) { return 1 }
        if neighbours(u, p) { return 1 }
        return NO
    }

    /// `t` has a letter the word hasn't at `i`: a vowel or h, a doubled letter, or a key next to its neighbour.
    private static func extraCost(_ t: [UInt16], _ i: Int) -> Int {
        let c = t[i]
        if VOWELS.contains(c) || c == H { return 1 }
        if (i > 0 && t[i - 1] == c) || (i + 1 < t.count && t[i + 1] == c) { return 1 }
        if (i > 0 && neighbours(c, t[i - 1])) || (i + 1 < t.count && neighbours(c, t[i + 1])) { return 1 }
        return NO
    }

    /// Edits from the question's `t` to the word `p` counting only those people make: a letter left out, an extra
    /// letter (`extraCost`), a swapped letter (`swapCost`), two neighbours swapped; `cap` + 1 when it must exceed `cap`.
    public static func humanDistance(_ ts: String, _ ps: String, cap: Int) -> Int {
        let t = Array(ts.utf16), p = Array(ps.utf16)
        if abs(t.count - p.count) > cap { return cap + 1 }
        var d = Array(repeating: Array(repeating: NO, count: p.count + 1), count: t.count + 1)
        d[0][0] = 0
        for i in 0...t.count {
            for j in 0...p.count {
                if i == 0 && j == 0 { continue }
                var best = NO
                if i > 0 && j > 0 { best = min(best, d[i - 1][j - 1] + swapCost(t[i - 1], p[j - 1])) }
                if i > 0 { best = min(best, d[i - 1][j] + extraCost(t, i - 1)) }
                if j > 0 { best = min(best, d[i][j - 1] + 1) }
                if i > 1 && j > 1 && t[i - 1] == p[j - 2] && t[i - 2] == p[j - 1] { best = min(best, d[i - 2][j - 2] + 1) }
                d[i][j] = min(best, NO)
            }
        }
        return min(d[t.count][p.count], cap + 1)
    }

    /// Edits a typo may have: none under 4 letters, 1 for 4 to 5, 2 from 6.
    public static func tolerance(_ term: String) -> Int {
        let n = term.u16Count
        return n < 4 ? 0 : n < 6 ? 1 : 2
    }

    /// `term` is a word of `words`, or a typo of one: same first letter, within `tolerance` edits of the word or its start.
    public static func nearSpelling(_ term: String, _ words: Set<String>) -> Bool {
        if words.contains(term) { return true }
        let k = tolerance(term)
        let n = term.u16Count
        // A short word: only itself, or the start of a passage word (a stem against the whole word).
        if k == 0 { return words.contains { (1...3).contains($0.u16Count - n) && $0.u16StartsWith(term, at: 0) } }
        let human = lookAlikes
        func close(_ p: String) -> Bool { editDistance(term, p, cap: k) <= k && (!human || humanDistance(term, p, cap: k) <= k) }
        let first = term.utf16.first!
        return words.contains { w in
            let wn = w.u16Count
            return wn > 0 && w.utf16.first! == first && abs(wn - n) <= k + 3 && (close(w) || (wn > n && close(w.u16Take(n))))
        }
    }

    /// Edit distance with two neighbours swapped as one edit (optimal string alignment: "Moutn" is 1 from Mount, Levenshtein
    /// says 2; on 138 generated typos it kept 3 more questions' sources and lost no catch), or `cap` + 1 as soon as it
    /// must exceed `cap`.
    public static func editDistance(_ as_: String, _ bs: String, cap: Int) -> Int {
        let a = Array(as_.utf16), b = Array(bs.utf16)
        if abs(a.count - b.count) > cap { return cap + 1 }
        var prev2 = [Int](repeating: 0, count: b.count + 1)
        var prev = Array(0...b.count)
        var cur = [Int](repeating: 0, count: b.count + 1)
        if a.count >= 1 {
            for i in 1...a.count {
                cur[0] = i
                var rowMin = cur[0]
                if b.count >= 1 {
                    for j in 1...b.count {
                        var d = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                        if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] { d = min(d, prev2[j - 2] + 1) }
                        cur[j] = d
                        rowMin = min(rowMin, d)
                    }
                }
                if rowMin > cap { return cap + 1 }
                let t = prev2; prev2 = prev; prev = cur; cur = t
            }
        }
        return prev[b.count]
    }

    private static let marks = Rx("\\p{Mn}+")
    private static let wordsRx = Rx("[\\p{L}\\p{N}]+")

    /// Lower case without accents, as the packs' FTS5 index reads text (remove_diacritics).
    public static func fold(_ text: String) -> String { marks.replace(Js.nfd(text.lowercased()), with: "") }

    /// The question's words no installed format-2 pack has, or none when the check doesn't apply: no pack in the
    /// question's language, or fewer than `minArticles` articles in it.
    public static func unknownWords(_ query: String, _ packs: [OpenPack], minArticles: Int64 = MIN_ARTICLES) -> [String] {
        let wiki: [WikiPack] = packs.compactMap { if case .format2(_, let p) = $0 { return p } else { return nil } }
        if wiki.isEmpty { return [] }
        guard let lang = PackLanguageOrder.questionLanguage(query) else { return [] }
        let own = wiki.filter { PackLanguageOrder.normalize($0.meta["language"]) == lang }
        if own.isEmpty || own.reduce(0, { $0 + $1.articleCount }) < minArticles { return [] }
        // A pack that can't tell (a failing read) makes no claim: nothing is unknown. A pack with every word: the same.
        for p in wiki {
            guard let u = try? p.unknownTerms(query), !u.isEmpty else { return [] }
        }
        // Then per question word: unknown when no pack has it. Packs stem differently (an English pack's porter gives
        // "glamsterland", a Portuguese pack's unicode61 "glamsterlands"), so their own terms can't be intersected. The
        // word is named by the term of the first pack in the question's language.
        let ownIds = Set(own.map { ObjectIdentifier($0) })
        let ordered = own + wiki.filter { !ownIds.contains(ObjectIdentifier($0)) }
        var unknown: [String] = []
        for word in distinct(wordsRx.all(query).map(\.value)) {
            var term: String? = nil
            var known = false
            for p in ordered {
                guard let u = try? p.unknownTerms(word) else { return [] }
                if u.isEmpty { known = true; break }
                if term == nil { term = u[0] }
            }
            if !known, let term, !unknown.contains(term) { unknown.append(term) }
        }
        return withoutRealWords(query, unknown, lang, wiki)
    }

    /// `terms` without those every question word of which is a real word, not a name (`RealWords`: "cozinhei", "hubby",
    /// "unclog"). Runs only when a question has an unknown term: a few lookups per question word and candidate form.
    private static func withoutRealWords(_ query: String, _ terms: [String], _ lang: String, _ wiki: [WikiPack]) -> [String] {
        if terms.isEmpty || !realWords { return terms }
        let hasAny: ([String]) -> Bool = { ws in wiki.contains { (try? $0.hasAnyWord(ws)) ?? false } }
        let wanted = Set(terms)
        var surfaces: [String: Set<String>] = [:]
        for w in distinct(wordsRx.all(query).map { $0.value.lowercased() }) {
            for p in wiki {
                for t in (try? p.termsOf(w)) ?? [] where wanted.contains(t) { surfaces[t, default: []].insert(w) }
            }
        }
        return terms.filter { t in
            guard let s = surfaces[t] else { return true }
            return !s.allSatisfy { RealWords.known($0, query, lang, hasAny) }
        }
    }

    /// Nothing relevant: `found` isn't empty, and a word of the question is unknown to the packs and not spelled in `found`.
    public static func declines(_ query: String, _ packs: [OpenPack], _ found: [Chunk], minArticles: Int64 = MIN_ARTICLES) -> Bool {
        !missingWords(query, packs, found, minArticles: minArticles).isEmpty
    }

    /// The question's terms unknown to the packs and not spelled in `found` (none when `found` is empty).
    public static func missingWords(_ query: String, _ packs: [OpenPack], _ found: [Chunk], minArticles: Int64 = MIN_ARTICLES) -> [String] {
        if found.isEmpty { return [] }
        let unknown = unknownWords(query, packs, minArticles: minArticles)
        if unknown.isEmpty { return [] }
        var words = Set<String>()
        for c in found { for m in wordsRx.all(fold("\(c.title)\n\(c.body)")) { words.insert(m.value) } }
        return unknown.filter { !nearSpelling($0, words) }
    }
}
