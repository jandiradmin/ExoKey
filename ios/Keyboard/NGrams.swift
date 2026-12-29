import Foundation

/// What the user writes after what: word pairs and triples learned from their own typing ("доброе" → "утро",
/// "спасибо большое" → "за"). Kept on the phone (the app group folder); used to suggest the next word / phrase.
final class NGrams {
    static let shared = NGrams()

    /// "w1" → next → count, "w1 w2" → next → count (lower case)
    private var next: [String: [String: Int]] = [:]
    /// How often the user wrote each word at all ("привет", "здравствуйте"), stored in `next` under this key.
    private static let wordsKey = "\u{1}words"
    /// How the user starts a text ("Привет", "Добрый день"), stored in `next` under this key.
    private static let startsKey = "\u{1}starts"
    /// Whole addresses the user wrote: e-mails ("name@mail.com") and links ("www.site.com"), stored under this key.
    private static let emailsKey = "\u{1}emails"
    /// The user's own words that are not in the dictionary, stored under this key.
    private static let ownKey = "\u{1}own"
    private static func isMeta(_ k: String) -> Bool { k.hasPrefix("\u{1}") }
    private var dirty = false
    private let saveQueue = DispatchQueue(label: "ngrams-save", qos: .utility)
    private static let maxContexts = 30_000

    private let url: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: KLog.group)?
        .appendingPathComponent("Library/ngrams.json")

    private init() {
        if let u = url, let d = try? Data(contentsOf: u), let m = try? JSONDecoder().decode([String: [String: Int]].self, from: d) {
            next = m
        }
        // older files: the word counts start from the pairs already learned
        if next[Self.wordsKey] == nil {
            var w: [String: Int] = [:]
            for (ctx, m) in next where !ctx.contains(" ") && !Self.isMeta(ctx) { for (k, c) in m { w[k, default: 0] += c } }
            next[Self.wordsKey] = w
        }
    }

    /// The words of the current sentence before the cursor (lower case, letters only): a new sentence starts fresh.
    static func sentenceWords(_ before: String) -> [String] {
        let sentence = before.split(omittingEmptySubsequences: false, whereSeparator: { ".!?\n".contains($0) }).last ?? ""
        return sentence.lowercased().split(whereSeparator: { !($0.isLetter || $0 == "-" || $0 == "'" || $0 == "’") }).map(String.init)
    }

    /// Learns the last word of `words` after the one/two before it.
    func learn(_ words: [String]) {
        guard let w = words.last, w.count >= 1 else { return }
        let n = words.count
        if n >= 2 { bump(words[n - 2], w) }
        if n >= 3 { bump(words[n - 3] + " " + words[n - 2], w) }
        next[Self.wordsKey, default: [:]][w, default: 0] += 1          // the first word of a sentence too ("Привет")
        dirty = true
        scheduleSave()
    }

    /// A word that is not in the dictionary and has no clear fix ("exokey", a login, slang): only counted.
    /// Written 3+ times, it becomes the user's own word (suggested, learned in pairs). Counted apart from the
    /// dictionary words: 1.0.1 kept typos ("хорощо") among those.
    func learnNew(_ w: String) {
        if (next[Self.ownKey]?.count ?? 0) >= 20_000, next[Self.ownKey]?[w] == nil {
            next[Self.ownKey] = next[Self.ownKey]?.filter { $0.value > 1 }     // forget words seen once
        }
        next[Self.ownKey, default: [:]][w, default: 0] += 1
        dirty = true
        scheduleSave()
    }

    /// A whole e-mail address the user wrote.
    func learnEmail(_ e: String) {
        var m = next[Self.emailsKey] ?? [:]
        if m[e] == nil, m.count >= 500 { m = m.filter { $0.value > 1 } }
        m[e, default: 0] += 1
        next[Self.emailsKey] = m
        dirty = true
        scheduleSave()
    }

    /// The user's own addresses (written twice or more) that start like the typed text, most written first.
    /// A link only once the text looks like one ("www", "http", a dot): "cnn" stays a word.
    func emails(startingWith prefix: String) -> [String] {
        let p = prefix.lowercased()
        let linkLike = p.contains(".") || p.hasPrefix("www") || p.hasPrefix("http")
        return (next[Self.emailsKey] ?? [:]).filter { $0.value >= 2 && $0.key.count > p.count && $0.key.hasPrefix(p)
            && ($0.key.contains("@") || linkLike) }
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
    }

    /// "name@mail.com" (trailing punctuation dropped), lower case; nil if the token is not an address.
    static func email(_ token: Substring) -> String? {
        let t = token.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)»\"'"))
        guard let at = t.firstIndex(of: "@"), at != t.startIndex else { return nil }
        let host = t[t.index(after: at)...]
        guard !host.contains("@"), let dot = host.lastIndex(of: "."), dot != host.startIndex,
              host[host.index(after: dot)...].count >= 2, host[host.index(after: dot)...].allSatisfy(\.isLetter),
              !t.contains(where: \.isWhitespace) else { return nil }
        return t
    }

    /// "www.cnn.com", "github.com/user", "https://site.org/a" (trailing punctuation dropped), lower case; nil if not a link.
    static func link(_ token: Substring) -> String? {
        let t = token.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)»\"'(«"))
        guard t.allSatisfy(\.isASCII), !t.contains("@") else { return nil }
        let rest = t.hasPrefix("https://") ? t.dropFirst(8) : t.hasPrefix("http://") ? t.dropFirst(7) : Substring(t)
        let host = rest.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }),
              let tld = parts.last, tld.count >= 2, tld.allSatisfy(\.isLetter) else { return nil }
        return t
    }

    /// Part of an address or a number, not a word: "www.cnn", "name@gm", "site.com/pa", "192.168.5".
    /// Nothing in it is fixed, suggested as a word, learned as a word, or ended with a full stop.
    static func isTech(_ token: Substring) -> Bool {
        let t = token.drop { "(«\"'".contains($0) }
        guard t.contains(where: { $0.isLetter || $0.isNumber }) else { return false }
        if t.contains("@") || t.contains("://") { return true }
        guard t.allSatisfy(\.isASCII) else { return false }          // "т.е", "и.т.д" stay words
        if t.dropFirst().contains("/") { return true }
        // a dot with something after it
        if let d = t.firstIndex(of: "."), t[t.index(after: d)...].contains(where: { $0.isLetter || $0.isNumber }) { return true }
        return false
    }

    func learnStart(_ s: String) {
        guard !s.isEmpty else { return }
        next[Self.startsKey, default: [:]][s.lowercased(), default: 0] += 1
        dirty = true
        scheduleSave()
    }

    /// What to offer in an empty field: the user's own beginnings in this language (3+ times), then greetings.
    func starts(_ lang: KeyboardLang, hour: Int, limit: Int) -> [String] {
        let mine = (next[Self.startsKey] ?? [:]).filter { $0.value >= 3 && KeyboardLang.of($0.key) == lang }
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(3).map(\.key)
        var seen = Set<String>()
        return Array((mine + Greeting.list(lang, hour: hour)).filter { seen.insert($0.lowercased()).inserted }.prefix(limit))
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    private func bump(_ ctx: String, _ w: String) {
        if next[ctx] == nil, next.count >= Self.maxContexts {
            // forget the contexts seen least
            let weakest = next.filter { !Self.isMeta($0.key) }.min { $0.value.values.reduce(0, +) < $1.value.values.reduce(0, +) }?.key
            if let k = weakest { next[k] = nil }
        }
        next[ctx, default: [:]][w, default: 0] += 1
    }

    /// Next words after the sentence so far, most likely first: the last two words, then the last one.
    /// Seen at least twice and a good share of the times; more frequent ones go first.
    func predict(after words: [String], limit: Int = 3) -> [String] {
        var out: [String] = []
        var seen = Set<String>()
        func add(_ ctx: String) {
            let m = next[ctx] ?? [:], total = m.values.reduce(0, +)
            // a habit: written here at least twice and at least a quarter of the times
            // (once is chance: "for it" → "possible to", "на" → "траве")
            for (w, c) in m.sorted(by: { $0.value > $1.value }) where c >= 2 && c * 4 >= total && seen.insert(w).inserted {
                out.append(w)
            }
        }
        let n = words.count
        if n >= 2 { add(words[n - 2] + " " + words[n - 1]) }
        if n >= 1 { add(words[n - 1]) }
        return Array(out.prefix(limit))
    }

    /// A short phrase: the likely next word and, if it is also a habit, the word after it ("доброе" → "утро всем").
    func phrase(after words: [String]) -> String? {
        guard let w1 = predict(after: words, limit: 1).first else { return nil }
        guard let w2 = predict(after: words + [w1], limit: 1).first else { return nil }
        return w1 + " " + w2
    }

    /// How often `w` followed the last word(s): to rank completions of the word being typed.
    func count(of w: String, after words: [String]) -> Int {
        let n = words.count
        var c = 0
        if n >= 1 { c += next[words[n - 1]]?[w] ?? 0 }
        if n >= 2 { c += 3 * (next[words[n - 2] + " " + words[n - 1]]?[w] ?? 0) }
        return c
    }

    /// How many times the user wrote this word.
    func count(of w: String) -> Int { max(next[Self.wordsKey]?[w] ?? 0, next[Self.ownKey]?[w] ?? 0) }

    /// Is it the user's own word: not in the dictionary, no clear fix, written 3+ times?
    func isOwn(_ w: String) -> Bool { (next[Self.ownKey]?[w] ?? 0) >= 3 }

    /// The user's own frequent words that start like the typed text, most written first (written 3+ times).
    func frequent(startingWith prefix: String, limit: Int = 3) -> [String] {
        guard !prefix.isEmpty else { return [] }
        let m = (next[Self.wordsKey] ?? [:]).merging(next[Self.ownKey] ?? [:], uniquingKeysWith: max)
        return m.filter { $0.value >= 3 && $0.key.count > prefix.count && $0.key.hasPrefix(prefix) }
            .sorted { $0.value > $1.value }.prefix(limit).map(\.key)
    }

    private var saveScheduled = false

    /// Written a few seconds after the last word, off the main thread.
    private func scheduleSave() {
        guard dirty, !saveScheduled else { return }
        saveScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in
            saveScheduled = false
            dirty = false
            let snapshot = next, u = url
            saveQueue.async {
                guard let u, let d = try? JSONEncoder().encode(snapshot) else { return }
                try? d.write(to: u, options: .atomic)
            }
        }
    }
}

/// The first words of a message for someone whose habits are not known yet; the greeting follows the time of day.
enum Greeting {
    static func list(_ lang: KeyboardLang, hour: Int) -> [String] {
        let part = (5..<12).contains(hour) ? 0 : (12..<18).contains(hour) ? 1 : 2
        switch lang {
        case .ru: return ["Привет", ["Доброе утро", "Добрый день", "Добрый вечер"][part], "Здравствуйте"]
        case .uk: return ["Привіт", ["Доброго ранку", "Добрий день", "Добрий вечір"][part], "Вітаю"]
        case .en: return ["Hi", ["Good morning", "Good afternoon", "Good evening"][part], "Hello"]
        case .es: return ["Hola", ["Buenos días", "Buenas tardes", "Buenas noches"][part], "Qué tal"]
        case .pt: return ["Oi", ["Bom dia", "Boa tarde", "Boa noite"][part], "Olá"]
        case .fr: return ["Salut", ["Bonjour", "Bonjour", "Bonsoir"][part], "Coucou"]
        }
    }
}
