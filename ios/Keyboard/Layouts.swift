import UIKit

enum KeyboardLang: String, CaseIterable {
    case en, ru
    var title: String { self == .en ? "English" : "Русский" }
    var locale: String { self == .en ? "en-US" : "ru-RU" }
    var next: KeyboardLang { self == .en ? .ru : .en }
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
}

enum Layouts {
    /// The digits and the bottom row are laid out on an 11-key grid that fills the width (as in SwiftKey).
    static let grid: CGFloat = 11
    /// Letter rows fill the width, as in SwiftKey: English has 10 keys in a row, Russian 11.
    static func grid(_ rows: [[Key]]) -> CGFloat { rows.map { $0.reduce(0) { $0 + $1.width } }.max() ?? grid }
    /// ⇧ and ⌫: as wide as a letter in Russian (9 letters between them), 1.5 letters in English (7 letters).
    static func edge(_ lang: KeyboardLang) -> CGFloat { lang == .en ? 1.5 : 1.0 }
    /// The digits row is lower than the letter rows.
    static let digitsRowWeight: CGFloat = 0.82

    private static func row(_ s: String, alts: [Character: [String]] = [:]) -> [Key] {
        s.map { Key(kind: .char(String($0)), alts: alts[$0] ?? []) }
    }

    /// Inch fractions on the key of their first digit (long press): "1/8", typed as plain text so calculators
    /// (ExoCalc: 1/8") read them.
    static let fractions: [Character: [String]] = ["1": ["1/8", "1/4", "1/2"], "3": ["3/8", "3/4"], "5": ["5/8"], "7": ["7/8"]]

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
        case .ru:
            return [
                row("йцукенгшщзх", alts: ["е": ["ё"], "х": ["ъ"]]),
                row("фывапролджэ"),
                [Key(kind: .shift, width: edge)] + row("ячсмитьбю", alts: ["ь": ["ъ"]]) + [Key(kind: .backspace, width: edge)],
            ]
        }
    }

    static let symbols: [[Key]] = [
        row("-/:;()$&@\"", alts: ["$": ["€", "₴", "£", "¥"], "-": ["–", "—"], "\"": ["«", "»", "„", "“", "”"]]),
        row("[]{}#%^*+=", alts: ["%": ["‰"], "=": ["≈", "≠"]]),
        [Key(kind: .char("_"), width: 1)] + row("\\|~<>'`") + [Key(kind: .char("…")), Key(kind: .backspace, width: 1)],
    ]

    /// The number pad: big digit keys in the middle (as on a phone), the symbols used with numbers around them.
    /// Plain data, so the same pad can be reused by the Android keyboard. (A first version: the side keys are a guess.)
    static let numbers: [[Key]] = {
        func k(_ s: String, _ w: CGFloat, _ alts: [String] = []) -> Key { Key(kind: .char(s), alts: alts, width: w) }
        let side: CGFloat = 1.2, mid: CGFloat = 1.5
        return [
            [k("+", side, ["±"]), k("1", mid, fractions["1"]!), k("2", mid), k("3", mid, fractions["3"]!), k("-", side, ["–", "—"])],
            [k("*", side, ["×"]), k("4", mid), k("5", mid, fractions["5"]!), k("6", mid), k("/", side, ["÷"])],
            [k("(", side, ["["]), k("7", mid, fractions["7"]!), k("8", mid), k("9", mid), k(")", side, ["]"])],
            [k("=", side, ["≈", "≠"]), k(",", mid), k("0", mid), k(".", mid), Key(kind: .backspace, width: side)],
        ]
    }()

    /// The emoji key on the letters page (a setting, on by default).
    static var emojiKey: Bool { KLog.defaults.object(forKey: "emojiKey") as? Bool ?? true }

    static func bottom(_ page: KeyboardPage, globe: Bool) -> [Key] {
        // proportions of SwiftKey's bottom row (11-key grid)
        // letters: [#+=][123]…  symbols: [ABC][123]…  numbers: [ABC][#+=]…
        var r = [Key(kind: page == .letters ? .symbols : .letters, width: 1.3)]
        r.append(Key(kind: page == .numbers ? .symbols : .numbers, width: 1.1))
        if globe { r.append(Key(kind: .globe, width: 1.1)) }
        if page == .letters, emojiKey { r.append(Key(kind: .emoji, width: 1.1)) }
        r.append(Key(kind: .space))
        if page == .numbers {
            r.append(Key(kind: .char("%"), alts: [":", "$", "€", "₴"], width: 1.2))
        } else {
            r.append(Key(kind: .char("."), alts: ["?", ",", "!", "/", "'", "\"", "-", ":", ";"], width: 1.2))
        }
        r.append(Key(kind: .ret, width: 1.3))
        return r
    }
}
