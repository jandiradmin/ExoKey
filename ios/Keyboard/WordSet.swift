import Foundation

/// A sorted word list (one word per line, byte order), memory-mapped and searched in place: the dictionary's
/// unverified forms ("сегодн", "немног", "встетиться" — not confirmed by the spelling dictionary).
final class WordSet {
    private let data: Data
    private var starts: [Int32] = []

    init?(url: URL) {
        guard let d = try? Data(contentsOf: url, options: .alwaysMapped) else { return nil }
        data = d
        starts = lineStarts(d)
    }

    func contains(_ w: String) -> Bool {
        let key = Array(w.utf8)
        return data.withUnsafeBytes { (p: UnsafeRawBufferPointer) -> Bool in
            var lo = 0, hi = starts.count - 1
            while lo <= hi {
                let mid = (lo + hi) / 2
                let a = Int(starts[mid])
                var b = a
                while b < p.count, p[b] != 10 { b += 1 }
                var c = 0, i = 0
                while c == 0 {
                    if i == key.count { c = (a + i == b) ? 0 : 1; break }
                    if a + i == b { c = -1; break }
                    c = Int(p[a + i]) - Int(key[i])
                    i += 1
                }
                if c == 0 { return true }
                if c < 0 { lo = mid + 1 } else { hi = mid - 1 }
            }
            return false
        }
    }

    /// Words that start like `p` and are longer (at most `limit` of them are looked at).
    func starting(with p: String, limit: Int = 300) -> [String] {
        let key = Array(p.utf8)
        return data.withUnsafeBytes { (b: UnsafeRawBufferPointer) -> [String] in
            func line(_ i: Int) -> ArraySlice<UInt8> {
                let a = Int(starts[i])
                var e = a
                while e < b.count, b[e] != 10 { e += 1 }
                return Array(b[a..<e])[...]
            }
            var lo = 0, hi = starts.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if line(mid).lexicographicallyPrecedes(key) { lo = mid + 1 } else { hi = mid }
            }
            var out: [String] = []
            while lo < starts.count, out.count < limit {
                let l = line(lo)
                guard l.starts(with: key) else { break }
                if l.count > key.count { out.append(String(decoding: l, as: UTF8.self)) }
                lo += 1
            }
            return out
        }
    }

    private static let sets = PerLanguage { l in Bundle.main.url(forResource: l.rawValue, withExtension: "unv").flatMap(WordSet.init) }
    static func unverified(_ l: KeyboardLang) -> WordSet? { sets[l] }

    /// First names and place names (lower case, all forms: "даша", "дашу"), never "fixed" into other words.
    private static let nameSets = PerLanguage { l in Bundle.main.url(forResource: l.rawValue, withExtension: "nam").flatMap(WordSet.init) }
    static func names(_ l: KeyboardLang) -> WordSet? { nameSets[l] }
}

/// Where the lines of a file begin.
func lineStarts(_ d: Data) -> [Int32] {
    d.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
        guard let base = p.baseAddress else { return [] }
        var out: [Int32] = [], s = 0
        out.reserveCapacity(p.count / 16)
        while s < p.count {
            out.append(Int32(s))
            guard let e = memchr(base + s, 10, p.count - s) else { break }
            s = base.distance(to: UnsafeRawPointer(e)) + 1
        }
        return out
    }
}

/// A word file read the first time its language is needed (they used to be read for all languages at once, on the
/// main thread, while the keyboard was opening).
final class PerLanguage<T> {
    private var ready: [KeyboardLang: T?] = [:]
    private let lock = NSLock()
    private let load: (KeyboardLang) -> T?
    init(_ load: @escaping (KeyboardLang) -> T?) { self.load = load }
    subscript(_ l: KeyboardLang) -> T? {
        lock.lock(); defer { lock.unlock() }
        if let t = ready[l] { return t }
        let t = load(l)
        ready[l] = .some(t)
        return t
    }
}
