import Foundation
// What the emoji page offers for a text and for a search. xcrun swiftc -O -o /tmp/em tools/test/emoji/main.swift ios/Keyboard/EmojiNames.swift
//   Sources/ExoKey/WordDictionary.swift && /tmp/em ios/Resources/emoji-names.txt data/dict
EmojiNames.source = URL(fileURLWithPath: CommandLine.arguments[1])
let dicts = Lang.allCases.compactMap { WordDictionary(url: URL(fileURLWithPath: CommandLine.arguments[2] + "/\($0.rawValue).exd"), lang: $0) }
func freq(_ w: String) -> Int { dicts.map { Int($0.freq(w)) }.max() ?? 0 }
func ms(_ f: () -> Void) -> String { let t = Date(); f(); return String(format: "%.1f ms", Date().timeIntervalSince(t) * 1000) }
print("load", ms { EmojiNames.load() })
for t in ["поздравляю с днем рождения", "спасибо большое", "я тебя люблю", "привет", "ха-ха очень смешно", "мне грустно", "я так устал", "хорошо, договорились", "купил билеты на самолет",
          "едем на море", "котики", "вкусная пицца", "идем пить кофе", "это просто огонь", "спокойной ночи", "с новым годом", "жду тебя дома", "дождь весь день", "не знаю что делать", "я в шоке",
          "вітаю з днем народження", "дякую", "кохаю тебе", "добраніч", "happy birthday", "thank you so much", "I love you", "good night", "that is so funny", "see you at the beach", "как все это было вчера"] {
    print(t, "→", EmojiNames.fitting(t, freq: freq).joined(separator: " "), t.split(separator: " ").map { "\(freq($0.lowercased()) / 1000)" })
}
print("fitting", ms { for _ in 0..<100 { _ = EmojiNames.fitting("купил билеты на самолет и мы едем на море", freq: freq) } }, "for 100")
for q in ["к", "коты", "серд", "смею сл", "украина", "пиво", "birth", "огонь", "торт"] { print("search", q, "→", EmojiNames.search(q, limit: 10).joined(separator: " ")) }
print("search", ms { for _ in 0..<100 { _ = EmojiNames.search("с") } }, "for 100")
