import UIKit

enum KeyboardLang: String, CaseIterable {
    case en, ru, uk, es, pt, fr
    var title: String { switch self { case .en: return "English"; case .ru: return "Русский"; case .uk: return "Українська"; case .es: return "Español"; case .pt: return "Português"; case .fr: return "Français" } }
    var locale: String { switch self { case .en: return "en-US"; case .ru: return "ru-RU"; case .uk: return "uk-UA"; case .es: return "es-ES"; case .pt: return "pt-BR"; case .fr: return "fr-FR" } }
    /// The language for the dictionaries and text rules
    var dict: Lang { Lang(rawValue: rawValue) ?? .en }          // the Mac app doesn't know the newer ones: Latin rules
    /// The key that brings the letters back
    var abc: String { isCyrillic ? "АБВ" : "ABC" }
    var isCyrillic: Bool { self == .ru || self == .uk }
    /// Letters with a mark that people leave out or mistake ("cancion" → "canción").
    var marks: [Character: String] {
        switch self {
        case .es: return ["a": "á", "e": "é", "i": "í", "o": "ó", "u": "úü", "n": "ñ"]
        case .pt: return ["a": "ãáàâ", "e": "éê", "i": "í", "o": "óõô", "u": "úü", "c": "ç"]
        case .fr: return ["a": "àâ", "e": "éèêë", "i": "îï", "o": "ô", "u": "ùûü", "c": "ç", "y": "ÿ"]
        default: return [:]
        }
    }
    /// Its own letters outside a–z.
    private var ownLetters: String { marks.values.joined() + (self == .fr ? "œæ" : "") }

    /// The word file of a language ("exd" words, "unv" unconfirmed forms, "nam" names, "ngr" next words): inside the
    /// app, or downloaded by the ExoKey app into the shared folder.
    func file(_ ext: String) -> URL? {
        if let u = Bundle.main.url(forResource: rawValue, withExtension: ext) { return u }
        guard let u = LanguagePack.folder?.appendingPathComponent("\(rawValue).\(ext)"), FileManager.default.fileExists(atPath: u.path) else { return nil }
        return u
    }
    var installed: Bool { file("exd") != nil }

    /// The languages switched on in the settings (at least one), in the order the space swipe goes through them.
    static var enabled: [KeyboardLang] {
        let on = KLog.defaults.stringArray(forKey: "langs") ?? ["ru", "en"]
        let l = [KeyboardLang.ru, .uk, .en, .es, .pt, .fr].filter { on.contains($0.rawValue) && $0.installed }
        return l.isEmpty ? [.ru, .en] : l
    }
    var next: KeyboardLang {
        let e = Self.enabled
        guard let i = e.firstIndex(of: self) else { return e[0] }
        return e[(i + 1) % e.count]
    }
    /// The keyboard's language now (set by the keyboard), for words whose letters fit both Cyrillic languages.
    static var current: KeyboardLang = .ru

    /// The language of a word by its letters: "ñ" → es, "ã" → pt, "è" → fr (the keyboard's language first, if it has them); other Latin words go with the keyboard's Latin language; "і ї є ґ" → uk, "ы э ъ ё" → ru; other Cyrillic words
    /// go with the keyboard's Cyrillic language (or the first one switched on).
    static func of(_ w: String) -> KeyboardLang {
        let s = w.lowercased()
        guard s.unicodeScalars.contains(where: { (0x400...0x4FF).contains($0.value) }) else {
            let e = enabled
            let marked = s.filter { $0.isLetter && !$0.isASCII }
            if !marked.isEmpty, let l = ([current] + e).first(where: { l in marked.allSatisfy { l.ownLetters.contains($0) } }) { return l }
            return !current.isCyrillic ? current : e.first { !$0.isCyrillic } ?? .en
        }
        if s.contains(where: { "іїєґ".contains($0) }) { return .uk }
        if s.contains(where: { "ыэъё".contains($0) }) { return .ru }
        if current.isCyrillic { return current }
        return enabled.first(where: \.isCyrillic) ?? .ru
    }
}

enum KeyKind: Equatable {
    case char(String)     // lowercase text the key types
    case shift, backspace, symbols, letters, numbers, emoji, globe, space, ret
}

/// Which set of keys is on screen.
enum KeyboardPage: String {
    case letters, symbols, numbers
}

struct Key {
    let kind: KeyKind
    var alts: [String] = []       // long press
    var width: CGFloat = 1        // in letter-key units; a row is `Layouts.grid` units wide
    var isDigit = false
    var dark = false              // a sign on the number pad: drawn like ⇧ / ⌫, apart from the digits
}

enum Layouts {
    /// The digits and the bottom row are laid out on an 11-key grid that fills the width (as in SwiftKey).
    static let grid: CGFloat = 11
    /// Letter rows fill the width, as in SwiftKey: English has 10 keys in a row, Russian 11.
    static func grid(_ rows: [[Key]]) -> CGFloat { rows.map { $0.reduce(0) { $0 + $1.width } }.max() ?? grid }
    /// ⇧ and ⌫: as wide as a letter in Russian (9 letters between them), 1.5 letters in English (7 letters).
    static func edge(_ lang: KeyboardLang) -> CGFloat { lang.isCyrillic ? 1.0 : 1.5 }
    /// The digits row is lower than the letter rows.
    static let digitsRowWeight: CGFloat = 0.82

    private static func row(_ s: String, alts: [Character: [String]] = [:]) -> [Key] {
        s.map { Key(kind: .char(String($0)), alts: alts[$0] ?? []) }
    }

    /// Inch fractions on the key of their first digit (long press), one sign each: the same set as on ExoCalc's
    /// fraction key (AltKeys.frac), and its engine reads them: 5⅝" in mm.
    static let fractions: [Character: [String]] = ["1": ["½", "¼", "⅛", "¹⁄₁₆", "¹⁄₃₂"], "3": ["¾", "⅜"], "5": ["⅝"], "7": ["⅞"]]

    static let digits: [Key] = {
        let shifted: [Character: String] = ["1": "!", "2": "@", "3": "#", "4": "$", "5": "%",
                                            "6": "^", "7": "&", "8": "*", "9": "(", "0": ")"]
        return "1234567890".map { Key(kind: .char(String($0)), alts: [shifted[$0]!] + (fractions[$0] ?? []), width: grid / 10, isDigit: true) }
    }()

    /// Rare letters live on a long press so the keys of the common ones are wider.
    static func letters(_ lang: KeyboardLang) -> [[Key]] {
        let edge = Self.edge(lang)
        switch lang {
        case .en:
            return [
                row("qwertyuiop", alts: ["e": ["é", "è", "ê", "ë"], "u": ["ú", "ü"], "i": ["í", "ï"], "o": ["ó", "ö"]]),
                row("asdfghjkl", alts: ["a": ["á", "à", "ä"], "s": ["ß"]]),
                [Key(kind: .shift, width: edge)] + row("zxcvbnm", alts: ["c": ["ç"], "n": ["ñ"]]) + [Key(kind: .backspace, width: edge)],
            ]
        case .es:
            return [
                row("qwertyuiop", alts: ["e": ["é"], "u": ["ú", "ü"], "i": ["í"], "o": ["ó"]]),
                row("asdfghjklñ", alts: ["a": ["á"]]),
                [Key(kind: .shift, width: edge)] + row("zxcvbnm", alts: ["c": ["ç"]]) + [Key(kind: .backspace, width: edge)],
            ]
        case .pt:
            return [
                row("qwertyuiop", alts: ["e": ["é", "ê"], "u": ["ú", "ü"], "i": ["í"], "o": ["õ", "ó", "ô"]]),
                row("asdfghjkl", alts: ["a": ["ã", "á", "à", "â"]]),
                [Key(kind: .shift, width: edge)] + row("zxcvbnm", alts: ["c": ["ç"]]) + [Key(kind: .backspace, width: edge)],
            ]
        case .fr:
            // AZERTY as on Apple's keyboard, with the apostrophe of "l'homme" next to "n"
            return [
                row("azertyuiop", alts: ["a": ["à", "â", "æ"], "e": ["é", "è", "ê", "ë"], "y": ["ÿ"], "u": ["ù", "û", "ü"], "i": ["î", "ï"], "o": ["ô", "œ"]]),
                row("qsdfghjklm"),
                [Key(kind: .shift, width: edge)] + row("wxcvbn'", alts: ["c": ["ç"]]) + [Key(kind: .backspace, width: edge)],
            ]
        case .ru:
            return [
                row("йцукенгшщзх", alts: ["е": ["ё"]]),
                row("фывапролджэ"),
                [Key(kind: .shift, width: edge)] + row("ячсмитьбю", alts: ["ь": ["ъ"]]) + [Key(kind: .backspace, width: edge)],
            ]
        case .uk:
            // the Ukrainian layout (12 keys in the top row, as on Apple's); the apostrophe of "м'ясо" on "ь"
            return [
                row("йцукенгшщзхї", alts: ["г": ["ґ"]]),
                row("фівапролджє"),
                [Key(kind: .shift, width: edge)] + row("ячсмитьбю", alts: ["ь": ["'"]]) + [Key(kind: .backspace, width: edge)],
            ]
        }
    }

    static let symbols: [[Key]] = [
        row("-/:;()$&@\"", alts: ["$": ["€", "₴", "£", "¥"], "-": ["–", "—"], "\"": ["«", "»", "„", "“", "”"]]),
        row("[]{}#%^*+=", alts: ["%": ["‰"], "=": ["≈", "≠"]]),
        [Key(kind: .char("_"), width: 1)] + row("\\|~<>'`") + [Key(kind: .char("…")), Key(kind: .backspace, width: 1)],
    ]

    /// The number pad: digits on the left, signs on the right (darker keys). "5' 5⅝"".
    static let numbers: [[Key]] = {
        func d(_ s: String, _ alts: [String] = []) -> Key { Key(kind: .char(s), alts: alts, width: 1.4) }
        func g(_ s: String, _ alts: [String] = []) -> Key { Key(kind: .char(s), alts: alts, width: 1, dark: true) }
        return [
            [d("1", fractions["1"]!), d("2"), d("3", fractions["3"]!), g("+", ["±"]), g("-", ["–", "—"]), g("'", ["′"])],
            [d("4"), d("5", fractions["5"]!), d("6"), g("*", ["×"]), g("/", ["÷"]), g("\"", ["″"])],
            [d("7", fractions["7"]!), d("8"), d("9"), g("(", ["[", "{"]), g(")", ["]", "}"]), g("=", ["≈", "≠"])],
            [d(",", [";"]), d("0"), d(".", [":"]), g("%", ["‰", "$", "€", "₴"]), g("°"), Key(kind: .backspace, width: 1)],
        ]
    }()

    /// No sign twice on one page: a long-press variant that is a key of its own there is dropped, and one that is on
    /// two keys stays on the lower one (the bottom row first: "!" on "." rather than on "1").
    static func dedupe(_ rows: [[Key]]) -> [[Key]] {
        let keys = Set(rows.joined().compactMap { k -> String? in if case .char(let s) = k.kind { return s }; return nil })
        var seen = Set<String>()
        var out = rows
        for r in out.indices.reversed() {
            for i in out[r].indices {
                out[r][i].alts = out[r][i].alts.filter { !keys.contains($0) && seen.insert($0).inserted }
            }
        }
        return out
    }

    /// The emoji key on the letters page (a setting, on by default).
    static var emojiKey: Bool { KLog.defaults.object(forKey: "emojiKey") as? Bool ?? true }

    static func bottom(_ page: KeyboardPage, globe: Bool, lang: KeyboardLang) -> [Key] {
        // proportions of SwiftKey's bottom row (11-key grid)
        // [#+=][123][🙂] stand in the same place on every page; the one that is on is lit, a tap on it brings the letters back
        var r = [Key(kind: .symbols, width: 1.3), Key(kind: .numbers, width: 1.1)]
        if globe { r.append(Key(kind: .globe, width: 1.1)) }
        if emojiKey { r.append(Key(kind: .emoji, width: 1.1)) }
        r.append(Key(kind: .space))
        if page != .numbers {          // the pad has "." and the signs of its own
            r.append(Key(kind: .char("."), alts: lang == .es ? ["?", "¿", ",", "!", "¡", "/", "\"", "-", ":", ";"] : ["?", ",", "!", "/", "'", "\"", "-", ":", ";"], width: 1.2))
        }
        r.append(Key(kind: .ret, width: 1.3))
        return r
    }
}
