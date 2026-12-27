import Foundation

/// Emoji names and keywords in Russian, Ukrainian and English (Resources/emoji-names.txt, made from Unicode CLDR
/// annotations): "кот", "кіт", "cat" → 🐱. The spoken name comes first in each language, so it ranks first.
enum EmojiNames {
    private struct Hit { let emoji: Int32; let place: Int32 }
    private struct Index {
        var emoji: [String] = []
        var rank: [Int] = []                 // the most used first, 999 = not among them
        var words: [String] = []             // sorted by their bytes
        var hits: [[Hit]] = []               // for each word: its emoji, the best first
    }
    static var source = Bundle.main.url(forResource: "emoji-names", withExtension: "txt")
    private static let index: Index = {
        var x = Index()
        guard let url = source, let text = try? String(contentsOf: url, encoding: .utf8) else { return x }
        var d: [String: [Hit]] = [:]
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let f = line.split(separator: "\t")
            guard f.count == 3 else { continue }
            let n = Int32(x.emoji.count)
            x.emoji.append(String(f[0])); x.rank.append(Int(f[1]) ?? 999)
            for (i, w) in f[2].split(separator: " ").enumerated() { d[String(w), default: []].append(Hit(emoji: n, place: Int32(i))) }
        }
        x.words = d.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        x.hits = x.words.map { w in d[w]!.sorted { (x.rank[Int($0.emoji)], $0.place) < (x.rank[Int($1.emoji)], $1.place) } }
        return x
    }()

    static func load() { _ = index }

    private static func norm(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "ё", with: "е") }

    /// The words that begin with `p`.
    private static func range(_ p: String) -> Range<Int> {
        let ws = index.words, key = Array(p.utf8)
        func first(_ past: (String) -> Bool) -> Int {
            var a = 0, b = ws.count
            while a < b { let m = (a + b) / 2; if past(ws[m]) { b = m } else { a = m + 1 } }
            return a
        }
        let from = first { !$0.utf8.lexicographicallyPrecedes(key) }
        return from..<max(from, first { !$0.utf8.lexicographicallyPrecedes(key) && !$0.utf8.starts(with: key) })
    }

    private static func exact(_ w: String) -> Int? {
        let r = range(w)
        return r.isEmpty || index.words[r.lowerBound] != w ? nil : r.lowerBound
    }

    /// The word itself or another form of it ("котов", "коты" → "кот"): the same beginning, a short ending.
    private static func forms(_ w: String, exactOnly: Bool = false) -> [Int] {
        if let e = exact(w) { return [e] }
        guard !exactOnly, w.count >= 4 else { return [] }
        for cut in 1...2 where w.count - cut >= 2 + cut {
            let stem = String(w.dropLast(cut)), n = stem.count
            let near = range(stem).filter { index.words[$0].count <= n + (n >= 4 ? 2 : 1) }
            if !near.isEmpty { return near }
        }
        return []
    }

    /// The emoji for a word being typed: only an exact name or keyword ("кот" → 🐱), never a guess.
    static func best(for word: String) -> String? {
        let w = norm(word)
        guard w.count >= 3, let e = exact(w) else { return nil }
        return index.hits[e].first.map { index.emoji[Int($0.emoji)] }
    }

    /// Search: every word of the query starts a name word ("смею сл" → 😂). Best first. Another form of the word
    /// is looked for when nothing starts so ("коты").
    static func search(_ query: String, limit: Int = 40) -> [String] {
        let q = norm(query).split(separator: " ").map(String.init)
        guard !q.isEmpty else { return [] }
        var total: [Int32: Int]?
        for part in q {
            var score: [Int32: Int] = [:]
            var words = Array(range(part))
            if words.isEmpty { words = forms(part) }
            for i in words {
                let whole = index.words[i] == part ? 0 : 40      // "кот" before "который"
                for h in index.hits[i] { score[h.emoji] = min(score[h.emoji] ?? .max, Int(h.place) + whole) }
            }
            if let t = total { total = t.filter { score[$0.key] != nil }; for (k, v) in score where total![k] != nil { total![k]! += v } } else { total = score }
        }
        return (total ?? [:]).map { e, s -> (Int32, Int) in
            let r = index.rank[Int(e)]
            return (e, s + (r == 999 ? 0 : -20 + r / 10))          // the much-used ones first
        }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.prefix(limit).map { index.emoji[Int($0.0)] }
    }

    /// Emoji that go with the text before the cursor: the last words count most, a word that names few emoji more
    /// than one that names many ("глаза", "лицо"). `freq` (parts per billion): the commonest words ("так", "you")
    /// say nothing, common ones ("весь") count only as they are, not as a form of another word ("вес").
    static func fitting(_ text: String, limit: Int = 12, freq: (String) -> Int) -> [String] {
        let words = norm(String(text.suffix(200))).split { !($0.isLetter || $0 == "'") }.suffix(8).map(String.init)
        var score: [Int32: Double] = [:]
        for (back, w) in words.reversed().enumerated() where w.count >= 3 {
            let f = freq(w)
            guard f < 3_000_000 else { continue }
            for i in forms(w, exactOnly: f > 100_000) {
                let hits = index.hits[i]
                guard hits.count <= 60 else { continue }
                let weight = pow(0.8, Double(back)) / sqrt(Double(hits.count)) * (index.words[i] == w ? 1 : 0.7)
                for (n, h) in hits.prefix(6).enumerated() { score[h.emoji, default: 0] += weight * (1 - Double(n) * 0.1) }
            }
        }
        return score.sorted { ($0.value, -$0.key) > ($1.value, -$1.key) }.prefix(limit).map { index.emoji[Int($0.key)] }
    }
}
