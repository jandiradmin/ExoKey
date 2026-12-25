// xcrun swiftc -o /tmp/sn tools/test/snippets/main.swift Sources/ExoKey/Snippets.swift && /tmp/sn
import Foundation

enum Lang { case en, ru, uk }        // the app's own is in WordDictionary.swift

var bad = 0
func check<T: Equatable>(_ what: String, _ got: T, _ want: T) {
    if got == want { print("ok   \(what)") } else { bad += 1; print("FAIL \(what): \(got) ≠ \(want)") }
}
let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 9, minute: 5))!
func fill(_ t: String, _ v: [String: String] = [:], _ l: Lang) -> String { SnippetText.fill(t, values: v, lang: l, now: now) }

check("date en", fill("Dear {name}! Letter of {date}.", ["name": "Anna"], .en), "Dear Anna! Letter of 24 December 2026.")
check("date ru", fill("до {date+7}", [:], .ru), "до 31 декабря 2026")
check("date uk, over the year", fill("{date + 8}", [:], .uk), "1 січня 2027")
check("date back, time", fill("{date-24} {time}", [:], .en), "30 November 2026 09:05")
check("Russian words", fill("{дата} {время}", [:], .ru), "24 декабря 2026 09:05")
check("preset used", fill("Hi {name:colleague}", ["name": ""], .en), "Hi colleague")
check("one name twice, any case", fill("{Name} and {name}", ["Name": "Bo"], .en), "Bo and Bo")
check("value with braces is not filled again", fill("{a} {b}", ["a": "{b}", "b": "x"], .en), "{b} x")
check("other braces stay", fill("{} { } {\n}", [:], .en), "{} { } {\n}")
check("paragraphs and emoji", fill("🙂 {n}\n\nBye", ["n": "Ї"], .en), "🙂 Ї\n\nBye")
check("fields", SnippetText.fields("{date} {name} {firm:ACME} {Name:x} {time}"), [.init(name: "name", preset: "x"), .init(name: "firm", preset: "ACME")])
check("lang uk", SnippetText.lang(of: "Дякую, її {name}", fallback: .en), .uk)
check("lang ru", SnippetText.lang(of: "Это {ї}", fallback: .en), .ru)
check("lang cyrillic by layout", SnippetText.lang(of: "Дата {date}", fallback: .uk), .uk)
check("lang en in a Russian layout", SnippetText.lang(of: "Dear {имя}", fallback: .ru), .en)
let list = [Snippet(name: "thx", text: "a"), Snippet(name: "thxforletter", text: "b"), Snippet(name: "empty")]
check("match exact name", SnippetText.match([";thxforletter", "жерчащкдуееук"], in: list)?.text, "b")
check("match capitals", SnippetText.match([";THX"], in: list)?.text, "a")
check("no match without ;", SnippetText.match(["thx"], in: list)?.text, nil)
check("no match for a part", SnippetText.match([";th"], in: list)?.text, nil)
check("empty text never", SnippetText.match([";empty"], in: list)?.text, nil)
check("beginning", SnippetText.isBeginning(["жер", ";th"], in: list), true)
check("; alone is no beginning", SnippetText.isBeginning([";"], in: list), false)
check("clean name", SnippetText.cleanName(" ;my name="), "myname")
print(bad == 0 ? "all passed" : "\(bad) failed"); exit(bad == 0 ? 0 : 1)
