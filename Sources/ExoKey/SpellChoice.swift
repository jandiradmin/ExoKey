import Foundation

/// Typo correction by meaning: the dictionary finds words close to the typed one, the local model picks the one that
/// fits the text (or the typed word itself). Alone the model spells worse than the dictionary, and the dictionary
/// alone "corrects" slang and terms. Test: tools/test/typo/run.sh.
enum SpellChoice {
    static let limit = 8

    // MARK: keyboard

    private static let rows: [Lang: [String]] = [
        .en: ["qwertyuiop[]", "asdfghjkl;'", "zxcvbnm,."],
        .ru: ["йцукенгшщзхъ", "фывапролджэ", "ячсмитьбю"],
        .uk: ["йцукенгшщзхї", "фівапролджє", "ячсмитьбю"],
    ]
    private static let places: [Lang: [UInt16: (Double, Double)]] = rows.mapValues { rs in
        var m: [UInt16: (Double, Double)] = [:]
        for (y, r) in rs.enumerated() { for (x, c) in r.utf16.enumerated() { m[c] = (Double(x) + [0, 0.25, 0.75][y], Double(y)) } }
        return m
    }

    static func near(_ a: UInt16, _ b: UInt16, _ l: Lang) -> Bool {
        guard a != b, let p = places[l]?[a], let q = places[l]?[b] else { return false }
        return hypot(p.0 - q.0, p.1 - q.1) < 1.35
    }

    static func neighbours(_ a: UInt16, _ l: Lang) -> [UInt16] { (places[l] ?? [:]).keys.filter { near(a, $0, l) } }

    /// How unlike a slip it is to type `s` for `t`: a neighbouring key, swapped or doubled letters cost less.
    static func cost(_ typed: String, _ meant: String, _ l: Lang) -> Double {
        let s = Array(typed.utf16), t = Array(meant.utf16)
        guard !s.isEmpty, !t.isEmpty else { return 99 }
        var d = [[Double]](repeating: [Double](repeating: 0, count: t.count + 1), count: s.count + 1)
        for i in 1...s.count { d[i][0] = Double(i) }
        for j in 1...t.count { d[0][j] = Double(j) * 0.9 }
        for i in 1...s.count {
            for j in 1...t.count {
                let a = s[i - 1], b = t[j - 1]
                let change = a == b ? 0 : near(a, b, l) ? 0.55 : 1.2
                let beside = i > 1 && (a == s[i - 2] || near(a, s[i - 2], l)) || i < s.count && near(a, s[i], l)
                let missed = j > 1 && b == t[j - 2] ? 0.6 : 0.9
                var v = min(d[i - 1][j - 1] + change, d[i - 1][j] + (beside ? 0.6 : 1), d[i][j - 1] + missed)
                if i > 1, j > 1, a == t[j - 2], s[i - 2] == b { v = min(v, d[i - 2][j - 2] + 0.6) }
                d[i][j] = v
            }
        }
        return d[s.count][t.count] + (s[0] != t[0] && !near(s[0], t[0], l) ? 0.3 : 0)
    }

    /// The likeliest meant words first.
    static func ranked(_ typed: String, _ found: [(word: String, freq: Int)], _ l: Lang) -> [String] {
        found.map { ($0.word, cost(typed, $0.word, l) * 4 - log10(Double(max($0.freq, 1))) * 0.9) }
            .sorted { $0.1 < $1.1 }.prefix(limit).map(\.0)
    }

    // MARK: model

    static let system = "The user typed a text; its last word may contain a typing slip. You get numbered options. "
        + "Pick the word the person meant: it must fit the meaning and the grammar of the text. "
        + "If the typed word itself makes sense there (a name, slang, a brand, a technical term), pick it. Answer with the number only."

    /// Option 1 is always the typed word.
    static func prompt(before: String, typed: String, options: [String]) -> String {
        let list = options.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let text = (before.isEmpty ? "" : before + " ") + "[\(typed)]"
        return "<|im_start|>system\n\(system)<|im_end|>\n<|im_start|>user\nText: \(text)\nTyped: \(typed)\n\(list)<|im_end|>\n<|im_start|>assistant\n"
    }

    enum Verdict: Equatable { case keep, offer(String), replace(String) }

    /// `p`: how likely the model finds each option. `rare`: the typed word occurs in texts, though no spelling
    /// dictionary has it (slang, terms): replaced only for the plainest slip. A pick that is no usual slip is only offered.
    static func verdict(typed: String, options: [String], p: [Double], rare: Bool, _ l: Lang) -> Verdict {
        guard let i = p.indices.max(by: { p[$0] < p[$1] }), i > 0, i < options.count, p[i] > 0.5 else { return .keep }
        let w = options[i]
        let c = cost(typed, w, l)
        // two words out of one: only offered
        return !w.contains(" ") && p[i] >= 0.9 && c <= (rare ? 0.6 : autoCost(typed.count)) ? .replace(w) : .offer(w)
    }

    /// The most a slip may cost to be corrected without asking: one usual slip (a far key instead of the right one is
    /// none: "админка" → "админ", "серёгу" → "серьгу"), two in a long word.
    static func autoCost(_ letters: Int) -> Double { letters <= 4 ? 0.95 : letters <= 7 ? 1.15 : 2 }
}

extension SpellChoice {
    static func request(_ prompt: String, slot: Int) -> [String: Any] {
        ["prompt": prompt, "n_predict": 1, "temperature": 0, "cache_prompt": true, "n_probs": 20, "id_slot": slot]
    }

    /// The probability of each option's number; empty = no usable answer.
    static func answer(_ data: Data, count: Int) -> [Double] {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let top = (o["completion_probabilities"] as? [[String: Any]])?.first?["top_logprobs"] as? [[String: Any]] else { return [] }
        var p = [Double](repeating: 0, count: count)
        for t in top {
            guard let s = t["token"] as? String, let n = Int(s.trimmingCharacters(in: .whitespaces)), (1...count).contains(n),
                  let lp = t["logprob"] as? Double else { continue }
            p[n - 1] = max(p[n - 1], exp(lp))
        }
        return p.contains { $0 > 0 } ? p : []
    }
}
