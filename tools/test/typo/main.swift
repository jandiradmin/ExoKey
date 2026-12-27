import Foundation
// Typos in sentences through SpellIndex + SpellChoice and the model of the running app (port 8737). Columns of cases.tsv:
// language, meant word ("=": the typed one is right), text before, text after, typed word.
let root = URL(fileURLWithPath: CommandLine.arguments[1])
var ix: [Lang: (WordDictionary, SpellIndex)] = [:]
for l in Lang.allCases {
    guard let d = WordDictionary(url: root.appendingPathComponent("\(l.rawValue).exd"), lang: l) else { continue }
    let i = SpellIndex(lang: l, unverifiedURL: root.appendingPathComponent("\(l.rawValue).unverified")); i.build(d); ix[l] = (d, i)
}
func ask(_ prompt: String, _ n: Int) -> [Double] {
    var r = URLRequest(url: URL(string: "http://127.0.0.1:8737/completion")!); r.httpMethod = "POST"
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    r.httpBody = try! JSONSerialization.data(withJSONObject: SpellChoice.request(prompt, slot: 1))
    let s = DispatchSemaphore(value: 0); var out: [Double] = []
    URLSession.shared.dataTask(with: r) { d, _, _ in out = d.map { SpellChoice.answer($0, count: n) } ?? []; s.signal() }.resume()
    s.wait(); return out
}
_ = ask(SpellChoice.prompt(before: "a", typed: "b", options: ["b", "c"]), 2)
var n = [String: Int](), ms: [Double] = [], find: [Double] = []
for line in try! String(contentsOfFile: CommandLine.arguments[2], encoding: .utf8).split(separator: "\n") {
    let c = line.components(separatedBy: "\t"), l = Lang(rawValue: c[0])!, w = c[4].lowercased(), good = c[1] == "="
    let (d, i) = ix[l]!, f = d.freq(w)
    var v = SpellChoice.Verdict.keep, opts: [String] = [], p: [Double] = []
    if !(f > 0 && (!i.isUnverified(w) || f >= 2000)) {
        var t = Date(); opts = [w] + SpellChoice.ranked(w, i.candidates(for: w), l); find.append(-t.timeIntervalSinceNow * 1000)
        if opts.count > 1 {
            t = Date(); p = ask(SpellChoice.prompt(before: c[2], typed: c[4], options: opts), opts.count); ms.append(-t.timeIntervalSinceNow * 1000)
            v = SpellChoice.verdict(typed: w, options: opts, p: p, rare: f > 0, l)
        }
    }
    let what: String
    switch v {
    case .keep: what = good ? "good word: kept" : "typo: nothing"
    case .offer(let x): what = good ? "good word: OFFERED" : x == c[1].lowercased() ? "typo: offered right" : "typo: offered wrong"
    case .replace(let x): what = good ? "good word: REPLACED" : x == c[1].lowercased() ? "typo: replaced right" : "typo: REPLACED WRONG"
    }
    n[what, default: 0] += 1
    if !["good word: kept", "typo: replaced right"].contains(what) {
        let x: String; switch v { case .keep: x = "-"; case .offer(let o), .replace(let o): x = o }
        print("\(what)  \(c[4]) → \(x)  meant \(c[1])  cost \(String(format: "%.2f", x == "-" ? 0 : SpellChoice.cost(w, x, l))) freq \(f) p \(String(format: "%.2f", p.max() ?? 0))")
    }
}
print(); for (k, v) in n.sorted(by: { $0.key < $1.key }) { print(v, k) }
print("search", Int(find.sorted()[find.count / 2]), "ms, model", Int(ms.sorted()[ms.count / 2]), "ms (max \(Int(ms.max()!)))")
