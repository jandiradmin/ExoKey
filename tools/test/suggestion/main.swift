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
    (" file report.PDF is ready. We", true, false, 8, false, "file report.PDF is ready."),
    (" file report.PD", true, false, 8, true, "file"),            // the last word is not finished
    (" the snake_case", true, false, 8, false, "the snake"),
    (" to john_smith@site.us. Then", true, false, 8, false, "to john_smith@site.us."),
]
for c in cases { check(SuggestionText.extract(c.0, afterSpace: c.1, midWord: c.2, maxWords: c.3, cut: c.4), c.5, c.0) }

// the same with the beginning of the address already typed
for (typed, raw, want) in [
    ("john", "_smith@site.us", "_smith@site.us"), ("https://site.us", "/my_page?id=5", "/my_page?id=5"), ("https://site.us/a", "?", ""),
    ("report", ".PDF", ".PDF"), ("договор", ".Однако", ""), ("john", "_smith", ""), ("admin@site.co", ".uk", ".uk"),
] { check(SuggestionText.extract(raw, afterSpace: false, midWord: true, maxWords: 8, cut: false, typed: typed), want, typed + "|" + raw) }

for (text, s, want) in [
    ("admin@site.", " us", "us"), ("write to admin@", " site.us", "site.us"), ("https://site.", " com", "com"), ("www.", " site.com", "site.com"),
    ("admin@site.us.", " Thanks", ""), ("admin@site.co.", " uk", ""), ("https://site.us/", " page", ""), ("https://site.us/a.", " We", ""),
    ("name.", " surname@site.us", "surname@site.us"), ("john-", " smith@site.us", "smith@site.us"), ("Write me.", " surname@site.us", ""),
    ("john-", " smith", ""), ("well -", " yes", " yes"), ("admin@site.us,", " and", " and"), ("admin@site.us", " and", " and"), ("The end.", " We", " We"), ("see @", " you", " you"), ("admin@site. ", " us", " us"),
] { check(SuggestionText.joined(s, to: text), want, text + "|" + s) }

print(failed == 0 ? "ok" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
