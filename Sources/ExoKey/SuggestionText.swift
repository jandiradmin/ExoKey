import Foundation

/// The text of a suggestion, from what the model answered. Test: tools/test/suggestion/main.swift
enum SuggestionText {
    /// An address that can't end here goes on without a space: "admin@site." + " us" → "us".
    static func joined(_ s: String, to text: String) -> String {
        guard s.first == " ", addressUnfinished(text) else { return s }
        return String(s.drop { $0 == " " })
    }

    /// The text ends inside an e-mail address or a link: right after "@" or "://", or after the first dot of the site's
    /// name ("name@site.", "www."). After "name@site.us." a new sentence may start.
    static func addressUnfinished(_ text: String) -> Bool {
        guard let last = text.last, !last.isWhitespace else { return false }
        let token = String(text.reversed().prefix { !$0.isWhitespace }.reversed())
        let host: Substring
        if let r = token.range(of: "://", options: .backwards) { host = token[r.upperBound...] }
        else if let at = token.lastIndex(of: "@"), at != token.startIndex { host = token[token.index(after: at)...] }
        else if token.lowercased().hasPrefix("www.") { host = token.dropFirst(4) }
        else { return false }
        return host.isEmpty || (host.last == "." && !host.dropLast().contains("."))
    }

    /// Cleans the model output: limited number of words, up to the end of the sentence.
    static func extract(_ raw: String, afterSpace: Bool, midWord: Bool, maxWords: Int, cut: Bool) -> String {
        var s = raw
        if afterSpace {
            guard s.first == " " else { return "" }       // model glued text to the previous word
            s.removeFirst()
        }
        if let nl = s.firstIndex(where: \.isNewline) { s = String(s[..<nl]) }
        // escaped junk like "\n\n\n", markup, code
        if let bad = s.firstIndex(where: { "\\{}<>[]|`#*_=~^".contains($0) }) { s = String(s[..<bad]) }
        var out = ""
        var words = 0
        var inWord = midWord && (s.first?.isLetter ?? false)
        var ended = false
        var stoppedEarly = false
        let chars = Array(s)
        for (i, ch) in chars.enumerated() {
            let isW = ch.isLetter || ch.isNumber || ch == "'" || ch == "’" || ch == "-"
            if isW {
                if !inWord { inWord = true }
            } else if inWord {
                inWord = false
                words += 1
                if words >= maxWords && ch == " " { stoppedEarly = true; break }
            }
            // a dot with a small letter or digit right after it is inside an address or a number ("site.us", "1.0"), not the end
            // of the sentence; the last one so far, while more may come: not known yet, left out
            if ch == "." {
                if i + 1 < chars.count, chars[i + 1].isLowercase || chars[i + 1].isNumber { out.append(ch); continue }
                if i + 1 == chars.count, cut { stoppedEarly = true; break }
            }
            out.append(ch)
            if ".!?…".contains(ch) { ended = true; break }
            if out.count >= 120 { stoppedEarly = true; break }
        }
        // the last word may be unfinished (token limit, or the model stopped being sure in the middle of it)
        if !ended, !stoppedEarly, cut, inWord {
            if let sp = out.lastIndex(of: " "), sp != out.startIndex {
                out = String(out[..<sp])
            } else {
                // only a piece of a word ("рабо" + "т", or "раб" after a space): nothing rather than half a word
                return ""
            }
        }
        while let l = out.last, l == " " || l == "," || l == ";" || l == ":" || l == "—" || l == "(" || l == "\"" { out.removeLast() }
        // must be mostly letters, and no long runs of the same character
        let letters = out.filter { $0.isLetter }.count
        guard letters >= 1, Double(letters) / Double(max(1, out.filter { $0 != " " }.count)) > 0.6 else { return "" }
        var run = 1, prev: Character? = nil
        for ch in out { run = ch == prev ? run + 1 : 1; prev = ch; if run >= 4 { return "" } }
        return out
    }
}
