import Foundation

/// The user's shortcuts: "те = т.е. | то есть" — a typed word (or two: "и тд") offered as its expansions.
/// One shortcut a line; several expansions after "|", the first is the one Tab (or the first bar slot) takes.
/// Shared by the Mac app and the iPhone keyboard.
enum Abbreviations {
    static let defaultText = "те = т.е. | то есть\nкд = как дела?\nи тд = и так далее\nтд = т.д. | так далее"

    struct Entry { let words: [String]; let expansions: [String] }

    /// key: the shortcut's last word, lowercased → entries ending with it (longer shortcuts first)
    static func parse(_ text: String) -> [String: [Entry]] {
        var out: [String: [Entry]] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let eq = line.firstIndex(of: "=") else { continue }
            let words = line[..<eq].lowercased().split(separator: " ").map(String.init)
            let exps = line[line.index(after: eq)...].split(separator: "|")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard let last = words.last, !exps.isEmpty else { continue }
            out[last, default: []].append(Entry(words: words, expansions: exps))
        }
        for k in out.keys { out[k]!.sort { $0.words.count > $1.words.count } }
        return out
    }

    /// The shortcut that ends with `word`, given the words typed before it (`previous`, oldest first):
    /// how many words it takes and its expansions, in the case of what was typed ("Те" → "Т.е.").
    static func match(_ word: String, previous: [String], in table: [String: [Entry]]) -> (words: Int, expansions: [String])? {
        guard let entries = table[word.lowercased()] else { return nil }
        for e in entries {
            let before = e.words.dropLast()
            guard before.count <= previous.count,
                  zip(before, previous.suffix(before.count)).allSatisfy({ $0 == $1.lowercased() }) else { continue }
            let first = e.words.count > 1 ? previous[previous.count - before.count] : word
            // "Те" → "Т.е." (not "ТЕ": all caps stays as written in the list)
            let cap = first.first?.isUppercase == true && (first.count == 1 || first.dropFirst().contains { $0.isLowercase })
            return (e.words.count, e.expansions.map { cap ? $0.prefix(1).uppercased() + $0.dropFirst() : $0 })
        }
        return nil
    }
}
