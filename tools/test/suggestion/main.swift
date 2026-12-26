// What is left of the model's answer (SuggestionText).
// xcrun swiftc -o /tmp/su tools/test/suggestion/main.swift Sources/ExoKey/SuggestionText.swift && /tmp/su
import Foundation

var failed = 0
func check(_ got: String, _ want: String, _ what: String) {
    if got != want { failed += 1; print("FAIL \(what): «\(got)», expected «\(want)»") }
}
// raw answer, after a space, inside a word, max words, cut off → suggestion
let cases: [(String, Bool, Bool, Int, Bool, String)] = [
    (" подписать договор. Однако, у нас", true, false, 8, true, "подписать договор."),
    (" подписать договор.Однако", true, false, 8, true, "подписать договор."),
    (" виправити помилки", true, false, 8, true, "виправити"),
    ("ете, как у тебя дела", false, true, 8, true, "ете, как у тебя"),
    (" и", false, true, 8, false, " и"),
    ("ание", false, true, 8, false, "ание"),
    (" updated version of the document. I have", true, false, 3, true, "updated version of"),
    ("ять", false, true, 1, true, ""),
    ("\\n\\n\\n", false, true, 8, true, ""),
    // addresses and numbers
    ("@site.us", false, true, 8, false, "@site.us"),
    ("@site.us", false, true, 1, false, "@site.us"),
    ("@site.", false, true, 8, true, "@site"),               // more may come
    (".us", false, false, 8, false, ".us"),
    (" the site.us page", true, false, 8, false, "the site.us page"),
    (" version 1.0 is ready. We", true, false, 8, false, "version 1.0 is ready."),
    (" договор.", true, false, 8, false, "договор."),
]
for c in cases { check(SuggestionText.extract(c.0, afterSpace: c.1, midWord: c.2, maxWords: c.3, cut: c.4), c.5, c.0) }

for (text, s, want) in [
    ("admin@site.", " us", "us"), ("write to admin@", " site.us", "site.us"), ("https://site.", " com", "com"), ("www.", " site.com", "site.com"),
    ("admin@site.us.", " Thanks", " Thanks"), ("admin@site.us", " and", " and"), ("The end.", " We", " We"), ("see @", " you", " you"), ("admin@site. ", " us", " us"),
] { check(SuggestionText.joined(s, to: text), want, text + "|" + s) }

print(failed == 0 ? "ok" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
