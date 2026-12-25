import Foundation

/// A ready text called by its name: ";thx" and a space → the whole letter.
struct Snippet: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""            // without the ";"
    var text = ""

    /// Until the user changes the list
    static let examples = [Snippet(name: "thx", text: "Dear {name}!\n\nThank you for your letter of {date}.")]
}

/// Placeholders in a ready text: {name} and {name:default} are asked for, {date}, {date+7}, {time} are filled in.
enum SnippetText {
    struct Field: Equatable { let name: String; let preset: String }

    private static let pattern = try! NSRegularExpression(pattern: #"\{([^{}:\n]{1,40})(?::([^{}\n]*))?\}"#)
    private static let dayPattern = try! NSRegularExpression(pattern: #"^(date|дата)\s*(?:([+-])\s*(\d{1,4}))?$"#, options: .caseInsensitive)
    private static let timeWords: Set<String> = ["time", "время", "час"]

    /// What can be typed after ";": one word.
    static func cleanName(_ s: String) -> String {
        String(s.drop { $0 == ";" || $0.isWhitespace }.filter { !$0.isWhitespace && $0 != "=" })
    }

    private static func key(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces).lowercased() }

    private static func each(_ text: String, _ f: (NSRange, String, String?) -> Void) {
        let ns = text as NSString
        for m in pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            f(m.range, ns.substring(with: m.range(at: 1)), m.range(at: 2).location == NSNotFound ? nil : ns.substring(with: m.range(at: 2)))
        }
    }

    /// Fields to ask for, in the order of the text; the same name is asked once.
    static func fields(_ text: String) -> [Field] {
        var out: [Field] = []
        each(text) { _, name, preset in
            guard automatic(name, locale: Locale(identifier: "en_GB"), now: Date()) == nil, !key(name).isEmpty else { return }
            if let i = out.firstIndex(where: { key($0.name) == key(name) }) {
                if out[i].preset.isEmpty, let p = preset { out[i] = Field(name: out[i].name, preset: p) }
            } else {
                out.append(Field(name: name.trimmingCharacters(in: .whitespaces), preset: preset ?? ""))
            }
        }
        return out
    }

    /// The finished text. A field left empty gets its preset from the text, or nothing.
    static func fill(_ text: String, values: [String: String], lang: Lang, now: Date = Date()) -> String {
        let locale = Locale(identifier: [.en: "en_GB", .ru: "ru_RU", .uk: "uk_UA"][lang]!)
        let given = Dictionary(values.map { (key($0.key), $0.value) }, uniquingKeysWith: { a, _ in a })
        var out = "", at = 0
        let ns = text as NSString
        each(text) { r, name, preset in
            out += ns.substring(with: NSRange(location: at, length: r.location - at))
            at = r.location + r.length
            if let a = automatic(name, locale: locale, now: now) { out += a; return }
            if key(name).isEmpty { out += ns.substring(with: r); return }
            let v = given[key(name)] ?? ""
            out += v.isEmpty ? preset ?? "" : v
        }
        return out + ns.substring(from: at)
    }

    private static func automatic(_ name: String, locale: Locale, now: Date) -> String? {
        let n = key(name)
        let f = DateFormatter()
        f.locale = locale
        if timeWords.contains(n) { f.dateFormat = "HH:mm"; return f.string(from: now) }
        let ns = n as NSString
        guard let m = dayPattern.firstMatch(in: n, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var days = 0
        if m.range(at: 3).location != NSNotFound {
            days = (Int(ns.substring(with: m.range(at: 3))) ?? 0) * (ns.substring(with: m.range(at: 2)) == "-" ? -1 : 1)
        }
        f.dateFormat = "d MMMM yyyy"
        return f.string(from: Calendar.current.date(byAdding: .day, value: days, to: now) ?? now)
    }

    /// Language of the text for its dates. Cyrillic without letters of one language only: `fallback` (never English).
    static func lang(of text: String, fallback: Lang) -> Lang {
        var plain = "", at = 0
        let ns = text as NSString
        each(text) { r, _, _ in plain += ns.substring(with: NSRange(location: at, length: r.location - at)); at = r.location + r.length }
        let low = (plain + ns.substring(from: at)).lowercased()
        if low.contains(where: { "іїєґ".contains($0) }) { return .uk }
        if low.contains(where: { "ыэъё".contains($0) }) { return .ru }
        if low.unicodeScalars.contains(where: { (0x400...0x4FF).contains($0.value) }) { return fallback == .en ? .ru : fallback }
        return low.contains { $0.isASCII && $0.isLetter } ? .en : fallback
    }

    /// The snippet whose ";name" was typed. `typed`: the same keys as text of every active layout, so that ";thx"
    /// works in a Cyrillic layout too.
    static func match(_ typed: [String], in list: [Snippet]) -> Snippet? {
        let t = Set(typed.map { $0.lowercased() })
        return list.first { !$0.name.isEmpty && !$0.text.isEmpty && t.contains(";" + $0.name.lowercased()) }
    }

    /// The keys typed so far may still become a ";name" (at least one letter after the ";").
    static func isBeginning(_ typed: [String], in list: [Snippet]) -> Bool {
        typed.contains { t in t.count >= 2 && list.contains { (";" + $0.name).lowercased().hasPrefix(t.lowercased()) } }
    }
}
