import Foundation
// Which common dictionary words Decency hides: to look through for innocent ones. xcrun swiftc -O -o /tmp/dc tools/test/decency/main.swift
//   Sources/ExoKey/Decency.swift Sources/ExoKey/WordDictionary.swift && /tmp/dc data/dict
for l in Lang.allCases {
    let d = WordDictionary(url: URL(fileURLWithPath: CommandLine.arguments[1] + "/\(l.rawValue).exd"), lang: l)!
    var hit: [(String, Int)] = [], n = 0
    d.forEach(minFreq: 20) { b, f in let w = String(decoding: b, as: UTF8.self); n += 1; if Decency.isRude(w) { hit.append((w, f)) } }
    // the odd ones are found quicker by the letters they start with
    let heads = Dictionary(grouping: hit) { String($0.0.prefix(4)) }.sorted { $0.key < $1.key }.map { "\($0.value.max { $0.1 < $1.1 }!.0)" }
    print("   one of each beginning:", heads.joined(separator: " "))
    print("\(l.rawValue): \(hit.count) of \(n):", hit.sorted { $0.1 > $1.1 }.prefix(30).map(\.0).joined(separator: " "))
}
let ok = ["худой", "хутор", "хуже", "потреблять", "оскорблять", "колебания", "учебный", "лебедь", "употребил", "команда", "мандарин", "секунда", "себастьян", "упорно", "спорный", "Dickerson", "cockpit", "засада", "небо", "хлеба", "страховка", "страх", "анализ", "канал", "Essex", "sextant", "cocktail", "Dickens", "shift", "title", "ансамбля", "корабля", "рубля", "жопа"]
print("innocent but hidden:", ok.dropLast().filter { Decency.isRude($0) }, "rude and hidden:", Decency.isRude(ok.last!))
