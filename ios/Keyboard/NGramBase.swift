import Foundation

/// Built-in next words for everyone ("доброе" → "утро", "спасибо большое" → "за"), from open text corpora
/// (tools/build_ngrams.py). Sorted lines "context<TAB>next1 next2 next3", memory-mapped and searched in place.
final class NGramBase {
    private let data: Data
    private var starts: [Int32] = []

    init?(url: URL) {
        guard let d = try? Data(contentsOf: url, options: .alwaysMapped) else { return nil }
        data = d
        d.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
            var s = 0
            for i in 0..<p.count where p[i] == 10 { starts.append(Int32(s)); s = i + 1 }
            if s < p.count { starts.append(Int32(s)) }
        }
    }

    /// Next words after exactly this context (one word or two words with a space), most likely first.
    func next(_ context: String) -> [String] {
        let key = Array(context.utf8)
        return data.withUnsafeBytes { (p: UnsafeRawBufferPointer) -> [String] in
            var lo = 0, hi = starts.count - 1
            while lo <= hi {
                let mid = (lo + hi) / 2
                let a = Int(starts[mid])
                var tab = a
                while tab < p.count, p[tab] != 9, p[tab] != 10 { tab += 1 }
                // compare the line's context (bytes a..<tab) with the key
                var c = 0, i = 0
                while true {
                    if i == key.count { c = (a + i == tab) ? 0 : 1; break }
                    if a + i == tab { c = -1; break }
                    c = Int(p[a + i]) - Int(key[i])
                    if c != 0 { break }
                    i += 1
                }
                if c == 0 {
                    guard tab < p.count, p[tab] == 9 else { return [] }
                    var end = tab + 1
                    while end < p.count, p[end] != 10 { end += 1 }
                    let s = String(decoding: UnsafeRawBufferPointer(rebasing: p[(tab + 1)..<end]), as: UTF8.self)
                    return s.split(separator: " ").map(String.init)
                }
                if c < 0 { lo = mid + 1 } else { hi = mid - 1 }
            }
            return []
        }
    }

    private static let bases: [KeyboardLang: NGramBase] = {
        var r: [KeyboardLang: NGramBase] = [:]
        for l in KeyboardLang.allCases {
            if let u = Bundle.main.url(forResource: l.rawValue, withExtension: "ngr"), let b = NGramBase(url: u) { r[l] = b }
        }
        return r
    }()

    /// The language of the sentence: Cyrillic letters → ru, else en.
    static func lang(of words: [String]) -> KeyboardLang {
        words.last.map { $0.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) } } == true ? .ru : .en
    }

    /// Next words after the sentence so far: the last two words first, then the last one.
    static func predict(after words: [String], lang: KeyboardLang? = nil) -> [String] {
        guard let last = words.last, let b = bases[lang ?? Self.lang(of: words)] else { return [] }
        let norm = { (w: String) in w.replacingOccurrences(of: "ё", with: "е") }
        var out: [String] = []
        if words.count >= 2 { out += b.next(norm(words[words.count - 2] + " " + last)) }
        for w in b.next(norm(last)) where !out.contains(w) { out.append(w) }
        return out
    }
}
