import Foundation
// The iPhone keyboard's automatic correction (ios/Keyboard/Suggester.swift) on the sentences of tools/test/typo/cases.tsv,
// run on the Mac: the same code and dictionaries, no phone. Run: tools/test/ios-typo/run.sh
enum SuggestionBar { static let slots = 3 }
enum KLog { static let defaults = UserDefaults(suiteName: "exokey.ios-typo-test")!; static func write(_ s: String) {} }

let rows: [KeyboardLang: [String]] = [.ru: ["йцукенгшщзх", "фывапролджэ", "ячсмитьбю"], .uk: ["йцукенгшщзх", "фівапролджє", "ячсмитьбю"],
                                      .en: ["qwertyuiop", "asdfghjkl", "zxcvbnm"], .es: ["qwertyuiop", "asdfghjklñ", "zxcvbnm"],
                                      .pt: ["qwertyuiop", "asdfghjkl", "zxcvbnm"], .fr: ["azertyuiop", "qsdfghjklm", "wxcvbn"]]
/// As KeyboardView.updateNeighbors: keys around each letter on the screen (rows are centred).
func neighbors(_ l: KeyboardLang) -> Suggester.Neighbors {
    var at: [Character: (Double, Double)] = [:]
    let r = rows[l]!, wide = Double(r.map(\.count).max()!)
    for (y, s) in r.enumerated() { for (x, c) in s.enumerated() { at[c] = (Double(x) + (wide - Double(s.count)) / 2, Double(y)) } }
    return at.mapValues { p in Set(at.filter { let dx = abs($0.value.0 - p.0), dy = abs($0.value.1 - p.1); return dx + dy > 0 && dx <= 1.3 && dy < 1.1 }.keys) }
}
/// OLD=1: only the quick rules, to compare.
let old = ProcessInfo.processInfo.environment["OLD"] != nil
extension Suggester {
    func result(_ w: String, before: String, lang: KeyboardLang, near: Neighbors) -> (fix: String?, offers: [String]) {
        if !old { return look(w, before: before, lang: lang, near: near) }
        let q = fixes(norm(w, lang), lang: lang, near: near, final: true, deep: true)
        return (autocorrect(w, before: before, lang: lang, near: near, finalFixes: q), q.filter { $0.p >= 0.25 || $0.w.contains(" ") }.map(\.w))
    }
}
let part = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""      // "cases" or a language
let near = Dictionary(uniqueKeysWithValues: KeyboardLang.allCases.map { ($0, neighbors($0)) })
func cases() {
var n = [String: Int](), ms: [Double] = []
for line in try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n") {
    let c = line.components(separatedBy: "\t"), l = KeyboardLang(rawValue: c[0])!, typed = c[4], good = c[1] == "="
    KeyboardLang.current = l
    let sg = Suggester.shared, before = c[2].isEmpty ? "" : c[2] + " "
    let t = Date()
    let (fix, offers) = sg.result(typed, before: before, lang: l, near: near[l]!)
    ms.append(-t.timeIntervalSinceNow * 1000)
    let offer = offers.first
    let meant = sg.norm(c[1], l), what: String
    if let fix { what = good ? "good word: REPLACED" : fix == meant ? "typo: replaced right" : "typo: REPLACED WRONG" }
    else if let offer { what = good ? "good word: offered" : offer == meant ? "typo: offered right" : "typo: offered wrong" }
    else { what = good ? "good word: kept" : "typo: nothing" }
    n[what, default: 0] += 1
    if !["good word: kept", "typo: replaced right"].contains(what) {
        print("\(what)  \(typed) → \(fix ?? offer ?? "-")  meant \(c[1])  freq \(sg.freq(sg.norm(typed, l), l))   \(offers.prefix(4))")
    }
}
print(); for (k, v) in n.sorted(by: { $0.key < $1.key }) { print(v, k) }
print("time \(Int(ms.sorted()[ms.count / 2])) ms (max \(Int(ms.max()!))) on the Mac")
}
if part == "cases" { cases(); exit(0) }
if let l = KeyboardLang(rawValue: part), !l.marks.isEmpty {
    // common words written without their marks ("rapido"): what becomes of them
    let sg = Suggester.shared, base = Dictionary(uniqueKeysWithValues: l.marks.flatMap { p in p.value.map { ($0, p.key) } })
    var n = [0, 0, 0, 0], bad: [String] = []
    WordDictionary(url: l.file("exd")!, lang: l.dict)!.forEach(minFreq: 5000) { b, f in
        let w = String(decoding: b, as: UTF8.self), plain = String(w.map { base[$0] ?? $0 })
        guard plain != w, w.count >= 2, WordSet.unverified(l)?.contains(w) != true else { return }
        if sg.isReal(plain, l) { n[3] += 1; return }
        let r = sg.result(plain, before: "", lang: l, near: near[l]!)
        if r.fix == w { n[0] += 1 } else { n[r.fix == nil ? 2 : 1] += 1; bad.append("\(plain)→\(r.fix ?? "-") (\(w))") }
    }
    print("\(l.rawValue): without marks: right \(n[0]), wrong \(n[1]), left as typed \(n[2]); a word of its own \(n[3])\n   ", bad.prefix(20).joined(separator: ", "))
}

// Words not chosen by hand: slips made at random in common words, and forms no spelling dictionary has (slang, terms,
// names and real typos), without the text around them.
struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s } }
var rng = Rng(s: 20261227)
func slip(_ w: [Character], _ l: KeyboardLang) -> [Character] {
    var c = w; let i = Int.random(in: 0..<c.count, using: &rng)
    switch Int.random(in: 0..<10, using: &rng) {
    case 0..<4: if let a = near[l]![c[i]]?.sorted().randomElement(using: &rng) { c[i] = a }
    case 4..<6: if i + 1 < c.count { c.swapAt(i, i + 1) }
    case 6..<8: if i > 0 { c.remove(at: i) }
    case 8: c.insert(c[i], at: i)
    default: if let a = near[l]![c[i]]?.sorted().randomElement(using: &rng) { c.insert(a, at: i) }
    }
    return c
}
for l in KeyboardLang.allCases where l.rawValue == part {
    KeyboardLang.current = l
    let sg = Suggester.shared
    let d = WordDictionary(url: l.file("exd")!, lang: l.dict)!
    var words: [String] = [], odd: [String] = []
    d.forEach(minFreq: 3) { b, f in
        let w = String(decoding: b, as: UTF8.self)
        guard w.count >= 4, w.allSatisfy(\.isLetter) else { return }
        if WordSet.unverified(l)?.contains(w) == true { if w.count >= 5, f < 1000 { odd.append(w) } } else if f >= 1000 { words.append(w) }
    }
    var r = [0, 0, 0, 0], wrong: [String] = [], t: [Double] = []
    for _ in 0..<700 {
        let w = words.randomElement(using: &rng)!
        var c = slip(Array(w), l)
        if w.count >= 8, Bool.random(using: &rng) { c = slip(c, l) }
        let typed = String(c)
        if typed == w || sg.isReal(typed, l) { continue }
        let t0 = Date(); let x = sg.result(typed, before: "", lang: l, near: near[l]!); t.append(-t0.timeIntervalSinceNow * 1000)
        if x.fix == w { r[0] += 1 } else if let f = x.fix { r[1] += 1; wrong.append("\(typed)→\(f) (\(w))") }
        else if x.offers.prefix(3).contains(w) { r[2] += 1 } else { r[3] += 1 }
    }
    let n = r.reduce(0, +)
    print("\(l.rawValue): slips \(n): right \(r[0] * 100 / n)%, wrong \(r[1] * 100 / n)%, offered \(r[2] * 100 / n)%, nothing \(r[3] * 100 / n)%; \(Int(t.sorted()[t.count / 2])) ms, max \(Int(t.max()!))")
    print("   wrong:", wrong.prefix(14).joined(separator: ", "))
    var ch: [String] = []
    for _ in 0..<700 { let w = odd.randomElement(using: &rng)!; if let f = sg.result(w, before: "", lang: l, near: near[l]!).fix { ch.append("\(w)→\(f)") } }
    print("   unknown forms replaced \(ch.count * 100 / 700)%:", ch.prefix(24).joined(separator: ", "))
}
