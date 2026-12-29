import UIKit

/// How the user speaks about themself: "я пошёл" / "я пошла" / no preference.
enum Gender: String { case masculine, feminine, none }

/// Word suggestions from the ExoKey dictionaries (same files as on the Mac: word forms with frequencies).
final class Suggester {
    static let shared = Suggester()     // the suggestion worker queue
    static let main = Suggester()       // the main thread: quick word checks (the dictionary reader isn't thread-safe)
    static let next = Suggester()       // the next-letter queue: which letters can continue the word
    private var dicts: [KeyboardLang: WordDictionary] = [:]

    private func dict(_ l: KeyboardLang) -> WordDictionary? {
        if let d = dicts[l] { return d }
        guard let url = l.file("exd"),
              let d = WordDictionary(url: url, lang: l.dict) else { return nil }
        dicts[l] = d
        return d
    }

    func norm(_ s: String, _ l: KeyboardLang) -> String { TextNorm.normalize(s, l.dict) }
    func freq(_ w: String, _ l: KeyboardLang) -> Int { dict(l)?.freq(Self.elided(w, l)?.rest ?? w) ?? 0 }

    /// French words that lose their last vowel before a vowel ("l'homme", "qu'il", "jusqu'ici"): the dictionary has the word after them.
    static let elisions = ["jusqu", "lorsqu", "puisqu", "quoiqu", "quelqu", "qu", "c", "d", "j", "l", "m", "n", "s", "t", "y"]
    /// "l'homme" → ("l'", "homme"); nil when nothing is elided. The apostrophe stays as typed (' or ’).
    static func elided(_ w: String, _ l: KeyboardLang) -> (head: String, rest: String)? {
        guard l == .fr, let i = w.firstIndex(where: { $0 == "'" || $0 == "’" }), elisions.contains(w[..<i].lowercased()) else { return nil }
        let rest = w[w.index(after: i)...]
        return rest.isEmpty ? nil : (String(w[...i]), String(rest))
    }

    /// The apostrophe left out: "jai" → "j'ai", "cetait" → "c'était", "quil" → "qu'il". Only into a common word that starts with a vowel or "h".
    private func missedApostrophe(_ key: String, _ l: KeyboardLang) -> String? {
        guard l == .fr, key.count >= 3, !key.contains("'"), !isReal(key, l) || unverified(key, l), !isName(key, l) else { return nil }
        let own = freq(key, l)
        var best: (w: String, f: Int)?
        for h in Self.elisions where h != "y" && key.hasPrefix(h) {
            let after = String(key.dropFirst(h.count))
            // "quelqun": one "u" for two
            let rests = [after] + (h.hasSuffix("u") ? ["u" + after] : [])
            for r in rests.filter({ r in r.first.map { "aeiouyhàâéèêëîïôœùûü".contains($0) && (h != "c" || "eéê".contains($0)) } ?? false })
                .flatMap({ [(w: $0, f: freq($0, l))] + markTwins($0, l) }) where r.f >= 20_000 && r.f >= 50 * own && !unverified(r.w, l) && r.f > best?.f ?? 0 {
                best = (h + "'" + r.w, r.f)
            }
        }
        return best?.w
    }

    /// The unverified list (forms the spelling dictionary doesn't confirm) also has real words ("пробую"):
    /// such a form is noise only when a confirmed word one slip away is 20× more frequent ("сегодн" → "сегодня").
    private func unverified(_ w: String, _ l: KeyboardLang) -> Bool { WordSet.unverified(l)?.contains(Self.elided(w, l)?.rest ?? w) ?? false }

    func isJunk(_ w: String, _ l: KeyboardLang) -> Bool {
        if let e = Self.elided(w, l) { return isJunk(e.rest, l) }
        guard unverified(w, l), let d = dict(l) else { return false }
        let f = d.freq(w)
        // noise in the corpus is a word with a letter missing ("сегодн", "немног", "встетиться"); a real short word
        // that merely looks like a common one ("веб", "лого" next to "вел", "того") is not noise
        return oneSlip(w, l, [:]).keys.contains { c in
            guard c.count == w.count + 1 else { return false }
            let fc = d.freq(c)
            return fc > 20 * max(1, f) && !unverified(c, l)
        } || isCommonTypo(w, l, d, f)
    }

    /// The corpus also has everyday typos ("хорощо", "првиет", "поянтно"): 5+ letters, a neighbour key, two letters
    /// swapped or one doubled away from a confirmed word thousands of times more frequent.
    private func isCommonTypo(_ w: String, _ l: KeyboardLang, _ d: WordDictionary, _ f: Int) -> Bool {
        guard w.count >= 5, let near = Self.keyNeighbors[l] else { return false }
        let c = Array(w)
        func common(_ t: [Character]) -> Bool {
            let s = String(t), fc = d.freq(s)
            return fc >= 3000 * max(1, f) && !unverified(s, l)
        }
        for i in 0..<c.count {
            for a in near[c[i]] ?? [] { var t = c; t[i] = a; if common(t) { return true } }
            if i + 1 < c.count, c[i] != c[i + 1] { var t = c; t.swapAt(i, i + 1); if common(t) { return true } }
            if i > 0, c[i] == c[i - 1] { var t = c; t.remove(at: i); if common(t) { return true } }
        }
        return false
    }

    /// Letters next to each other on the keys (the same or the next row).
    private static let keyNeighbors: [KeyboardLang: Neighbors] = {
        let rows: [KeyboardLang: [String]] = [.ru: ["йцукенгшщзх", "фывапролджэ", "ячсмитьбю"],
                                              .uk: ["йцукенгшщзх", "фівапролджє", "ячсмитьбю"],
                                              .en: ["qwertyuiop", "asdfghjkl", "zxcvbnm"],
                                              .es: ["qwertyuiop", "asdfghjklñ", "zxcvbnm"],
                                              .pt: ["qwertyuiop", "asdfghjkl", "zxcvbnm"],
                                              .fr: ["azertyuiop", "qsdfghjklm", "wxcvbn"]]
        return rows.mapValues { rows in
            let r = rows.map(Array.init)
            var out: Neighbors = [:]
            for y in 0..<r.count { for x in 0..<r[y].count {
                var s = Set<Character>()
                for y2 in max(0, y - 1)...min(r.count - 1, y + 1) {
                    for x2 in (x - 1)...(x + 1) where r[y2].indices.contains(x2) && (y2, x2) != (y, x) { s.insert(r[y2][x2]) }
                }
                out[r[y][x]] = s
            } }
            return out
        }
    }()

    func isReal(_ w: String, _ l: KeyboardLang) -> Bool { freq(w, l) > 0 && !isJunk(w, l) }

    /// A first name or a place in any form ("даша", "дашу", "абакане").
    func isName(_ w: String, _ l: KeyboardLang) -> Bool { WordSet.names(l)?.contains(Self.elided(w, l)?.rest ?? w) ?? false }
    /// A short name the frequency dictionary doesn't have ("яша", "зою"): the list also has abbreviations there
    /// ("инн"), so it is protected from fixes but never capitalized by itself.
    func isRareName(_ w: String, _ l: KeyboardLang) -> Bool { isName(w, l) && freq(w, l) == 0 }

    /// A capital letter in the middle of a sentence: the user pressed ⇧, so it is a name.
    static func isMidSentence(_ before: String) -> Bool {
        let t = before.trimmingCharacters(in: .whitespaces)
        guard let c = t.last else { return false }
        return c.isLetter || c.isNumber || c == ","
    }
    func prefixFreq(_ p: String, _ l: KeyboardLang) -> Int { dict(l)?.prefixFreq(Self.elided(p, l)?.rest ?? p) ?? 0 }

    /// Keys next to each letter on screen: a slip to a neighbour is the usual typo.
    typealias Neighbors = [Character: Set<Character>]

    /// Real words one slip away from a typo, best first. Scores: frequency × how likely the slip is.
    /// `final` — the word is finished (space): compare with the typed word itself; while typing, compare with
    /// everything that starts like it ("hel" stays a beginning of "hello", not a typo of "he").
    func fixes(_ key: String, lang: KeyboardLang, near: Neighbors, final: Bool = false, deep: Bool = false) -> [(w: String, s: Double, p: Double)] {
        if let e = Self.elided(key, lang) { return fixes(e.rest, lang: lang, near: near, final: final, deep: deep).map { (e.head + $0.w, $0.s, $0.p) } }
        guard key.count >= 3, let d = dict(lang) else { return [] }
        // a typed form the spelling dictionary doesn't confirm counts as not a word ("сегодн")
        // a finished word: a real but rare form ("аишу" — a name's form) yields only to a word that is far more
        // common one slip away (×1000: "пишу"); a common real word ("отдача", "пробую") stays as typed
        let rareName = final && isRareName(key, lang)
        if final, isName(key, lang), !rareName { return [] }        // "даша" is not a typo of "дала"
        let typedMass = max(1, final ? (isJunk(key, lang) ? 0 : d.freq(key)) : d.prefixFreq(key))
        // how much more common a fix must be: a likelier slip needs less (a neighbour key ×50, a far key ×400)
        func enough(_ f: Int, _ weight: Double) -> Bool {
            final && typedMass > 1 ? Double(f) * weight > 50 * Double(typedMass) : f > 20 * typedMass
        }
        // a real word, or the beginning of common words: nothing to fix (and no slow search on every key)
        if final ? (d.freq(key) >= 1000 && !isJunk(key, lang)) : typedMass >= 5000 { return [] }
        var out: [String: (s: Double, p: Double)] = [:]
        // p — how likely the slip itself is; s — frequency × p
        func add(_ w: String, _ f: Int, _ weight: Double) {
            // never into a form the spelling dictionary doesn't know, unless it is common in its own right
            if w.split(separator: " ").contains(where: { unverified(String($0), lang) && d.freq(String($0)) < 1000 }) { return }
            if Double(f) * weight > (out[w]?.s ?? 0) { out[w] = (Double(f) * weight, weight) }
        }
        for (cand, var weight) in oneSlip(key, lang, near) where final || cand.count >= key.count || typedMass <= 1 {
            // "нов" + space is a cut-short word, not "но" with an extra letter
            if final, cand.count < key.count, cand == String(key.dropLast()) { weight *= 0.1 }
            let f = d.freq(cand)
            if enough(f, weight) { add(cand, f, weight) }
        }
        // two neighbour keys missed in a short word ("tiu" → "you")
        if key.count <= 4, !near.isEmpty {
            let c = Array(key)
            for i in 0..<c.count {
                for j in (i + 1)..<max(i + 1, c.count) {
                    for a in near[c[i]] ?? [] {
                        for b in near[c[j]] ?? [] {
                            var t = c; t[i] = a; t[j] = b
                            let w = String(t), f = d.freq(w)
                            // two slips are much less likely than one ("ввл" is "ввел", not "ваш")
                            if enough(f, 0.1) { add(w, f, 0.1) }
                        }
                    }
                }
            }
        }
        // two slips in a longer word ("осдуим" → "обсудим", "фругков" → "фруктов"): the second slip is searched
        // only from first-slip variants that still begin a real word, so it stays fast
        if deep, key.count >= 5, (out.values.map(\.s).max() ?? 0) < 1000 {
            let first = oneSlip(key, lang, near).filter { $0.value >= 0.5 }
            for (v, w1) in first where d.prefixFreq(v) > 0 {
                for (cand, w2) in oneSlip(v, lang, near) where w2 >= 0.5 && cand != key {
                    let f = d.freq(cand)
                    if f >= 1000, enough(f, w1 * w2 * 0.5) { add(cand, f, w1 * w2 * 0.5) }
                }
            }
        }
        // while typing: a slip in the beginning of a longer word ("встети" → "встретиться")
        if !final {
            var best: (v: String, m: Double)?
            for (v, weight) in oneSlip(key, lang, near) where v.count >= key.count {
                let m = Double(d.prefixFreq(v)) * weight
                if m > 20 * Double(typedMass), m > (best?.m ?? 0) { best = (v, m) }
            }
            if let b = best { for c in d.topK(b.v, k: 2) where out[c.word] == nil { add(c.word, c.freq, 0.5) } }
        }
        // two words: a letter instead of the space, or the space missed ("аюнапример" → "а например")
        let c = Array(key)
        // (not in 3 letters: "вкс" is a slip in "вас", not "в с")
        if key.count >= 4, d.freq(key) == 0, d.prefixFreq(key) <= 1 {
            for i in 1..<c.count {
                for (right, weight) in [(String(c[(i + 1)...]), 0.5), (String(c[i...]), 0.3)] where !right.isEmpty {
                    let left = String(c[..<i])
                    let fl = d.freq(left), fr = d.freq(right)
                    // both real words; a one-letter word only if it is a common one ("а", "и", "I")
                    func ok(_ w: String, _ f: Int) -> Bool { f >= (w.count == 1 ? 1_000_000 : 20_000) }
                    if ok(left, fl), ok(right, fr) { add(left + " " + right, min(fl, fr), weight * 0.5) }
                }
            }
        }
        // a rare short name yields only to a very common word ("яша" stays, not "яда")
        if rareName, (out.values.map(\.s).max() ?? 0) < 100_000 { return [] }
        // the best few, without dictionary noise ("егодн", "подн")
        return Array(out.map { (w: $0.key, s: $0.value.s, p: $0.value.p) }.sorted { $0.s > $1.s }.prefix(8))
            .filter { $0.w.contains(" ") || !isJunk($0.w, lang) }
    }

    /// The fix to make on space: only when the typed word is not a word and one fix clearly wins.
    /// `before` — the text before the word: a word the user capitalized mid-sentence is a name, fixed only into a name.
    func autocorrect(_ word: String, before: String = "", lang: KeyboardLang, near: Neighbors, finalFixes: [(w: String, s: Double, p: Double)]? = nil) -> String? {
        guard word.count >= 3, word.allSatisfy({ $0.isLetter }), word.dropFirst().allSatisfy({ $0.isLowercase }) else { return nil }
        let key = norm(word, lang)
        // a real word is never replaced by itself, however rare ("веб", "лого"): only offered on the "↩" button
        let capital = word.first?.isUppercase == true
        guard !isReal(key, lang), !isName(key, lang) || (isRareName(key, lang) && !capital) else { return nil }
        let list = finalFixes ?? fixes(key, lang: lang, near: near, final: true)
        // only into a real, common word (the dictionary also has rare noise like "пожав", "немног")
        // and only by a likely slip: a neighbour key, swapped / missed / doubled letter, a letter for the space
        // (not "нов" → "но", not "млрко" → "марко"); two slips only in a 3-letter word ("tiu" → "you")
        let all = list.filter { $0.w.contains(" ") || freq($0.w, lang) >= 1000 }
        let fx = all.filter { $0.w.contains(" ") || $0.p >= 0.5 || (key.count == 3 && $0.p >= 0.1) }
        guard let best = fx.first else { return nil }
        let second = all.first { $0.w != best.w }?.s ?? 0
        let exact = isJunk(key, lang) ? 0 : Double(freq(key, lang))
        guard best.s >= 3 * second, exact * 100 < best.s else { return nil }
        if capital, Self.isMidSentence(before), !isName(best.w, lang) { return nil }
        return best.w
    }

    /// What a finished word becomes: `fix` — replaced by itself (⌫ brings the typed word back), `offers` — for the "↩" button.
    /// First the quick rules above, then a search for two slips in one word; the same costs of a slip as on the Mac.
    func look(_ word: String, before: String, lang: KeyboardLang, near: Neighbors) -> (fix: String?, offers: [String]) {
        // "l'hommme": the part after the apostrophe is the word
        if let e = Self.elided(word, lang) {
            let r = look(e.rest, before: before + e.head, lang: lang, near: near), head = norm(e.head, lang)
            let name = e.rest.first?.isUppercase == true          // "l'Itallie"
            func whole(_ w: String) -> String { head + (name ? w.prefix(1).uppercased() + w.dropFirst() : w) }
            return (r.fix.map(whole), r.offers.map(whole))
        }
        let key = norm(word, lang)
        // a rare word that is a far more common one without its mark ("voila", "anos", "amanha": "voilà", "años", "amanhã")
        if !lang.marks.isEmpty, key.allSatisfy({ $0.isASCII }), !isName(key, lang), !word.dropFirst().contains(where: \.isUppercase) {
            let own = freq(key, lang)
            if own > 0, own < 50_000, let best = markTwins(key, lang).first, best.f >= 20 * own, !Decency.isRude(best.w) { return (best.w, [best.w]) }
        }
        // a word the spelling dictionary confirms ("опечатки") is right, however rare: no "↩ отпечатки"
        if isReal(key, lang), !unverified(key, lang) { return (nil, []) }
        // the same letters without a mark ("comio") are that word ("comió"), not a common look-alike ("como")
        let twins = markTwins(key, lang)
        if let best = twins.first, freq(key, lang) == 0, !word.dropFirst().contains(where: \.isUppercase), !Decency.isRude(best.w) {
            let sure = twins.count < 2 || best.f >= 2 * twins[1].f
            return (sure ? best.w : nil, twins.prefix(3).map(\.w))
        }
        if let w = missedApostrophe(key, lang), word.dropFirst().allSatisfy({ $0.isLowercase }) { return (w, [w]) }
        let r = search(word, key: key, before: before, lang: lang, near: near)
        return (r.fix.flatMap { Decency.isRude($0) ? nil : $0 }, r.offers.filter { !Decency.isRude($0) })
    }

    /// Confirmed words that differ from `key` only by marks (one or two), the most frequent first.
    private func markTwins(_ key: String, _ lang: KeyboardLang) -> [(w: String, f: Int)] {
        guard let twin = Self.sameButMark[lang], !twin.isEmpty, key.count >= 2 else { return [] }
        let floor = key.count == 2 ? 200_000 : 20          // two letters are often an abbreviation: only "ça", "já", "só"
        func variants(_ c: [Character], from: Int) -> [(c: [Character], at: Int)] {
            guard from < c.count else { return [] }
            return (from..<c.count).flatMap { i -> [(c: [Character], at: Int)] in
                var out = (twin[c[i]] ?? []).map { a -> (c: [Character], at: Int) in var t = c; t[i] = a; return (t, i) }
                // "soeur" is "sœur"
                if lang == .fr, i + 1 < c.count, c[i + 1] == "e", let one: Character = c[i] == "o" ? "œ" : c[i] == "a" ? "æ" : nil {
                    out.append((Array(c[..<i]) + [one] + Array(c[(i + 2)...]), i))
                }
                return out
            }
        }
        func good(_ vs: [(c: [Character], at: Int)]) -> [(w: String, f: Int)] {
            vs.map { String($0.c) }.map { ($0, freq($0, lang)) }.filter { $0.1 >= floor && !unverified($0.0, lang) }.sorted { $0.1 > $1.1 }
        }
        let one = variants(Array(key), from: 0), found = good(one)
        let two = good(one.flatMap { variants($0.c, from: $0.at + 1) })
        // two marks missed in a common word beat one in a rare word ("cancao" is "canção", not "cancão")
        guard let a = found.first else { return two }
        return two.first.map { $0.f >= 50 * a.f } == true ? two : found
    }

    private func search(_ word: String, key: String, before: String, lang: KeyboardLang, near: Neighbors) -> (fix: String?, offers: [String]) {
        let quick = fixes(key, lang: lang, near: near, final: true, deep: true)
        // only likely slips are offered (not "кей" → "ей": dropping the first letter)
        let offers = quick.filter { $0.p >= 0.25 || $0.w.contains(" ") }.map(\.w)
        if let f = autocorrect(word, before: before, lang: lang, near: near, finalFixes: quick) { return (f, offers) }
        guard key.count >= 4, word.allSatisfy({ $0.isLetter }), word.dropFirst().allSatisfy({ $0.isLowercase }),
              !isReal(key, lang) || unverified(key, lang), !isName(key, lang) else { return (nil, offers) }
        let next = Set(NGramBase.predict(after: NGrams.sentenceWords(before), lang: lang))
        let own = Double(freq(key, lang))
        // the likeliest first: a common word, a cheap slip, a usual word after the ones before it
        let list = slips(key, lang).filter { !isJunk($0.w, lang) }
            .map { (w: $0.w, f: $0.f, cost: $0.cost, s: log10(Double($0.f)) * 0.9 - $0.cost * 4 + (next.contains($0.w) ? 1.5 : 0)) }
            .sorted { $0.s > $1.s }
        guard let best = list.first else { return (nil, offers) }
        var seen = Set<String>()
        // in a short word the search finds something near any slang word: the button only for what it would fix
        let all = ((key.count >= 8 && own == 0 ? list.prefix(3).map(\.w) : []) + offers).filter { seen.insert($0).inserted }
        let margin = best.s - (list.dropFirst().first?.s ?? -99)
        // a form met in texts that no spelling dictionary has is slang or a term ("докер") as often as a typo
        // ("просиходит"): fixed only in a long word, by the plainest slip, into a far more common word
        // two slips are trusted only in a long word ("Рустаму" is not "Густаву"), a short word has many neighbours
        let sure = own == 0 ? margin >= (key.count <= 5 ? 1.5 : Self.sureMargin) && best.cost <= (key.count <= 7 ? 1 : 2)
                && best.f >= (key.count <= 5 ? 1000 : key.count <= 6 ? 400 : 100)
            : key.count >= 6 && best.cost <= 0.65 && Double(best.f) >= 50 * own && margin >= Self.sureMargin
        if word.first?.isUppercase == true, Self.isMidSentence(before), !isName(best.w, lang) { return (nil, all) }
        return (sure ? best.w : nil, all)
    }
    private static let sureMargin = 1.0

    /// Dictionary words that `key` may be a slip of, up to the cost allowed for its length (one usual slip, two in a
    /// long word). Goes letter by letter only through beginnings that real words have, so it takes a few milliseconds.
    private func slips(_ key: String, _ lang: KeyboardLang) -> [(w: String, f: Int, cost: Double)] {
        guard let d = dict(lang), let abc = Self.alphabet[lang], let near = Self.keyNeighbors[lang] else { return [] }
        let c = Array(key), limit = SpellChoice.autoCost(c.count), minF = 100, twin = Self.sameButMark[lang]!
        var live: [String: Bool] = [:], best: [String: (f: Int, cost: Double)] = [:], seen: [String: Double] = [:]
        var steps = 0
        func alive(_ p: String) -> Bool {
            if let l = live[p] { return l }
            let l = d.prefixFreq(p) >= minF
            live[p] = l
            return l
        }
        func go(_ i: Int, _ p: String, _ cost: Double) {
            guard cost <= limit, steps < 6000, p.isEmpty || alive(p) else { return }
            let id = "\(i) \(p)"
            if let s = seen[id], s <= cost { return }
            seen[id] = cost
            steps += 1
            if i == c.count {
                let f = d.freq(p)
                if f >= minF, p != key, cost < best[p]?.cost ?? 99 { best[p] = (f, cost) }
            } else {
                go(i + 1, p + String(c[i]), cost)
                if i + 1 < c.count, c[i] != c[i + 1] { go(i + 2, p + String(c[i + 1]) + String(c[i]), cost + 0.6) }
                let beside = i > 0 && (c[i] == c[i - 1] || near[c[i - 1]]?.contains(c[i]) == true)
                    || i + 1 < c.count && (c[i] == c[i + 1] || near[c[i + 1]]?.contains(c[i]) == true)
                go(i + 1, p, cost + (beside ? 0.6 : 1) + (i == 0 ? 0.3 : 0))
                for a in abc where a != c[i] {
                    let close = near[c[i]]?.contains(a) == true
                    go(i + 1, p + String(a), cost + (twin[c[i]]?.contains(a) == true ? 0.15 : close ? 0.55 : i == 0 ? 1.5 : 1.2))
                }
            }
            for a in abc where cost + 0.6 <= limit { go(i, p + String(a), cost + (p.last == a ? 0.6 : 0.9) + (i == 0 ? 0.3 : 0)) }
        }
        go(0, "", 0)
        return best.map { ($0.key, $0.value.f, $0.value.cost) }
    }

    /// "оля" → "Оля", "париж" → "Париж": a word that is only ever a name or a place (never an ordinary word,
    /// so not "вера", "роман", "лена"), typed in lower case.
    func nameCase(_ word: String, _ lang: KeyboardLang) -> String? {
        if let e = Self.elided(word, lang) { return nameCase(e.rest, lang).map { e.head + $0 } }
        guard word.count >= 3, word.allSatisfy({ $0.isLetter || $0 == "-" }), word == word.lowercased(),
              isName(norm(word, lang), lang), !isRareName(norm(word, lang), lang) else { return nil }
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    func suggest(word: String, before: String, lang: KeyboardLang, gender: Gender, near: Neighbors = [:]) -> [String] {
        if let e = Self.elided(word, lang) { return suggest(word: e.rest, before: before + e.head, lang: lang, gender: gender, near: near).map { e.head + $0 } }
        let key = norm(word, lang)
        guard let d = dict(lang) else { return [] }
        // completions: longer words starting like this, most frequent first
        var cands: [(w: String, f: Int)] = d.topK(key, k: 16, limit: 30000).map { (w: $0.word, f: $0.freq) }
            .filter { !(unverified($0.w, lang) && $0.f < 1000) }
        // a typo: a word one slip away (wrong, missing, extra or swapped letter) that is far more frequent than
        // everything starting like the typed text ("превет" → "привет"; "hel" stays "hello", not "he")
        let fx = fixes(key, lang: lang, near: near)
        if let top = fx.first?.s {
            // fixes keep their order; their "frequency" is set above every completion so the filter below keeps them
            let lift = (cands.map(\.f).max() ?? 0) + 1
            cands = fx.prefix(3).enumerated().map { (w: $0.element.w, f: lift + Int($0.element.s / top * 1000) - $0.offset) } + cands
        }
        cands.removeAll { Decency.isRude($0.w) }
        // rare look-alikes and dictionary noise ("сегодн") next to a frequent word
        let top = cands.map(\.f).max() ?? 0
        cands.removeAll { $0.f * 200 < top }
        // the ending agrees with the subject of the clause: "я не почув" → почувствовал / почувствую, not
        // почувствуешь / почувствуй; "мы" → почувствовали / почувствуем
        if lang == .ru, let subj = subject(before) {
            if subj == "я" || subj == "ты", gender != .none {
                cands = cands.map { c in genderForm(c.w, gender, d).map { ($0, c.f) } ?? c }
            }
            let fit = Dictionary(cands.map { ($0.w, agreement($0.w, subj, d)) }, uniquingKeysWith: { a, _ in a })
            cands = cands.enumerated().sorted { (fit[$0.element.w] ?? 0, -$0.offset) > (fit[$1.element.w] ?? 0, -$1.offset) }.map(\.element)
        }
        var seen = Set<String>()
        var out = cands.map(\.w).filter { seen.insert($0).inserted }
        out.removeAll { $0 == key }       // the typed word itself isn't a suggestion
        // a capital letter: first names that start so ("Яш" → "Яша"), the shortest first, while there is room
        if word.first?.isUppercase == true, key.count >= 2, out.count < SuggestionBar.slots, let set = WordSet.names(lang) {
            let names = set.starting(with: key).filter { !seen.contains($0) }.map { (w: $0, f: d.freq($0)) }
                .sorted { (-$0.w.count, $0.f, $1.w) > (-$1.w.count, $1.f, $0.w) }
            out += names.prefix(2).map(\.w)
        }
        return Array(out.prefix(SuggestionBar.slots))
    }

    private static let alphabet: [KeyboardLang: [Character]] = [
        .ru: Array("абвгдежзийклмнопрстуфхцчшщъыьэюя"), .en: Array("abcdefghijklmnopqrstuvwxyz'"),
        .uk: Array("абвгґдеєжзиіїйклмнопрстуфхцчшщьюя'"), .es: Array("abcdefghijklmnopqrstuvwxyzñáéíóúü"),
        .pt: Array("abcdefghijklmnopqrstuvwxyzãáàâçéêíóõôúü"), .fr: Array("abcdefghijklmnopqrstuvwxyzàâæçéèêëîïôœùûüÿ'"),
    ]

    /// "o" and "ó", "n" and "ñ": the same letter but for its mark, the cheapest slip of all.
    private static let sameButMark: [KeyboardLang: [Character: Set<Character>]] = Dictionary(uniqueKeysWithValues: KeyboardLang.allCases.map { l in
        var m: [Character: Set<Character>] = [:]
        // a wrong mark too: "trés" is "très"
        for (a, bs) in l.marks { let all = Set([a] + Array(bs)); for b in all { m[b, default: []].formUnion(all.subtracting([b])) } }
        return (l, m)
    })

    /// All strings one typing slip away from `w`, with how likely that slip is.
    private func oneSlip(_ w: String, _ lang: KeyboardLang, _ near: Neighbors) -> [String: Double] {
        let c = Array(w), abc = Self.alphabet[lang]!
        var out: [String: Double] = [:]
        func put(_ s: [Character], _ p: Double) { let k = String(s); out[k] = max(out[k] ?? 0, p) }
        let unknownLayout = near.isEmpty, twin = Self.sameButMark[lang]!
        for i in 0..<c.count {
            // extra letter: likely when it sits next to its neighbour on screen or doubles it
            let adj = (i > 0 && (c[i - 1] == c[i] || near[c[i - 1]]?.contains(c[i]) == true))
                || (i + 1 < c.count && (c[i + 1] == c[i] || near[c[i + 1]]?.contains(c[i]) == true))
            // the first letter is almost always meant ("пмоему" is not "моему"); an extra first letter far from
            // the next one is even less likely ("цже" is "уже", not "же")
            put(Array(c[..<i] + c[(i + 1)...]), i == 0 ? (adj ? 0.2 : 0.075) : (adj ? 0.8 : 0.3))
            if i + 1 < c.count { var t = c; t.swapAt(i, i + 1); put(t, 0.6) }                 // swapped
            for a in abc where a != c[i] {                                                       // wrong letter
                var t = c; t[i] = a
                put(t, twin[c[i]]?.contains(a) == true ? 4 : unknownLayout ? 0.5 : (near[c[i]]?.contains(a) == true ? 1.0 : 0.12))
            }
        }
        for i in 0...c.count { for a in abc { var t = c; t.insert(a, at: i); put(t, 0.6) } }    // missed letter
        out[w] = nil
        return out
    }

    /// The sentence part before the word speaks about "я": one of its last three words.
    private static let pronouns: Set<String> = ["я", "ты", "он", "она", "оно", "мы", "вы", "они"]

    /// The personal pronoun that is the subject of the clause being typed (among its last 4 words), if any.
    private func subject(_ before: String) -> String? {
        let clause = before.split(omittingEmptySubsequences: false, whereSeparator: { ".!?\n,;:".contains($0) }).last ?? ""
        let words = clause.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "-" }).suffix(4).map(String.init)
        return words.last { Self.pronouns.contains($0) }
    }

    /// Does this word form agree with the subject? 1 — yes (a verb form of that person), -1 — a verb form of
    /// another person (or an imperative), 0 — not a personal verb form (infinitive, noun, adjective…).
    /// The form is told by its ending, checked against a sibling form in the dictionary ("почувствует" is a verb
    /// because "почувствуешь" exists; "совет" is not).
    private func agreement(_ w: String, _ subj: String, _ d: WordDictionary) -> Int {
        var s = w, refl: [String] = [""]
        if w.hasSuffix("ся") || w.hasSuffix("сь") { s = String(w.dropLast(2)); refl = ["ся", "сь"] }
        func has(_ x: String) -> Bool { refl.contains { d.freq(x + $0) > 0 } }
        func cut(_ k: Int) -> String { String(s.dropLast(k)) }
        func verb(_ stem: String) -> Bool { ["ешь", "ишь", "ёшь"].contains { has(stem + $0) } }
        func ends(_ e: [String]) -> Bool { e.contains { s.hasSuffix($0) } }
        var persons: Set<String>? = nil
        if s.hasSuffix("ли"), has(cut(1)) { persons = ["мы", "вы", "они"] }
        else if s.hasSuffix("ла"), has(cut(1)) { persons = ["я", "ты", "она"] }
        else if s.hasSuffix("ло"), has(cut(1)) { persons = ["оно"] }
        else if s.hasSuffix("л"), has(s + "а") { persons = ["я", "ты", "он"] }
        else if ends(["ешь", "ишь", "ёшь"]) { persons = ["ты"] }
        else if ends(["ете", "ите", "ёте"]), verb(cut(3)) { persons = ["вы"] }
        else if ends(["ет", "ит", "ёт"]), verb(cut(2)) { persons = ["он", "она", "оно"] }
        else if ends(["ем", "им", "ём"]), verb(cut(2)) { persons = ["мы"] }
        else if ends(["ют", "ут", "ят", "ат"]), verb(cut(2)) { persons = ["они"] }
        else if ends(["ю", "у"]), verb(cut(1)) { persons = ["я"] }
        else if s.hasSuffix("йте"), has(cut(2)) { persons = [] }                  // imperative: почувствуйте
        else if s.hasSuffix("й"), has(s + "те") { persons = [] }                  // почувствуй
        guard let p = persons else { return 0 }
        return p.contains(subj) ? 1 : -1
    }

    /// "я … сделал" / "я … сделала": the gender the user writes about themselves in, from the word just finished
    /// (`before` ends with it). Only past-tense verbs whose other-gender form exists, and only with "я" as the subject.
    func selfGender(_ before: String) -> Gender? {
        let t = before.lowercased()
        let w = String(t.reversed().prefix { $0.isLetter }.reversed())
        guard w.count >= 3, subject(String(t.dropLast(w.count))) == "я", let d = dict(.ru) else { return nil }
        let k = norm(w, .ru)
        // a verb has the plural past form too ("сделал" → "сделали"; "стол" → "стола" is a noun)
        // (a real form, not dictionary noise: "столи" is 2000 times rarer than "стол")
        let fk = d.freq(k)
        func plural(_ stem: String, _ refl: Bool) -> Bool { d.freq(stem + (refl ? "ись" : "и")) * 50 >= fk }
        if k.hasSuffix("лся"), genderForm(k, .feminine, d) != nil, plural(String(k.dropLast(2)), true) { return .masculine }
        if k.hasSuffix("л"), genderForm(k, .feminine, d) != nil, plural(k, false) { return .masculine }
        if k.hasSuffix("лась"), genderForm(k, .masculine, d) != nil, plural(String(k.dropLast(3)), true) { return .feminine }
        if k.hasSuffix("ла"), genderForm(k, .masculine, d) != nil, plural(String(k.dropLast(1)), false) { return .feminine }
        return nil
    }

    /// The same word in the user's grammatical gender (past tense and short adjectives), only if the dictionary knows it.
    private func genderForm(_ w: String, _ g: Gender, _ d: WordDictionary) -> String? {
        let f0 = d.freq(w)
        // a real counterpart, not a rare look-alike ("так" → "така")
        func real(_ s: String) -> String? { let f = d.freq(s); return f > 0 && f * 50 >= f0 ? s : nil }
        let chars = Array(w)
        let vowels = Set("аеёиоуыэюя")
        switch g {
        case .feminine:
            if w.hasSuffix("лся") { return real(String(w.dropLast(3)) + "лась") }
            guard let last = chars.last, !vowels.contains(last), last != "ь", last != "й" else { return nil }
            if let f = real(w + "а") { return f }                                       // ходил → ходила, рад → рада
            if chars.count >= 3, "еоё".contains(chars[chars.count - 2]) {               // пошел → пошла, должен → должна
                return real(String(chars.dropLast(2)) + String(last) + "а")
            }
            return nil
        case .masculine:
            if w.hasSuffix("лась") { return real(String(w.dropLast(4)) + "лся") }
            guard w.hasSuffix("ла") || w.hasSuffix("на"), chars.count >= 3 else { return nil }
            let base = String(chars.dropLast())                                          // ходила → ходил
            if let m = real(base) { return m }
            return real(String(chars.dropLast(2)) + "е" + String(chars[chars.count - 2])) // пошла → пошел, должна → должен
        case .none:
            return nil
        }
    }
}
