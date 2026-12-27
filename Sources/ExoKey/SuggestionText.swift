import Foundation

/// The text of a suggestion, from what the model answered. Test: tools/test/suggestion/main.swift
enum SuggestionText {
    /// What is typed since the last space.
    static func token(_ text: String) -> String { String(text.reversed().prefix { !$0.isWhitespace }.reversed()) }

    /// An e-mail address or a link (a mention "@name" is not).
    static func isAddress(_ token: String) -> Bool {
        token.dropFirst().contains("@") || token.contains("://") || token.lowercased().hasPrefix("www.")
    }

    /// A suggestion that starts with a space right after an address or a part of one. The address can't end here
    /// ("admin@site.", "www."): it goes on without the space. It may have ended or not ("admin@site.co.", "https://site.us/",
    /// "john-"): nothing, the next key tells.
    static func joined(_ s: String, to text: String) -> String {
        guard s.first == " ", let last = text.last, !last.isWhitespace else { return s }
        let typed = token(text), next = s.drop { $0 == " " }
        if isAddress(typed) || typed.hasSuffix("@") && typed.count > 1 {
            if addressUnfinished(typed) { return String(next) }
            return last.isLetter || last.isNumber || ",;:)!".contains(last) ? s : ""
        }
        // the first part of a name: "name." + " surname@site.us", "john-" + " smith@site.us"
        if ".-_".contains(last), isAddress(String(next.prefix { !$0.isWhitespace })) { return typed == text ? String(next) : "" }
        return last == "_" || last == "-" && typed.count > 1 ? "" : s
    }

    /// Right after "@" or "://", or after the first dot of the site's name ("name@site.", "www.").
    private static func addressUnfinished(_ token: String) -> Bool {
        let host: Substring
        if let r = token.range(of: "://", options: .backwards) { host = token[r.upperBound...] }
        else if let at = token.lastIndex(of: "@") { host = token[token.index(after: at)...] }
        else { host = token.dropFirst(4) }
        return host.isEmpty || (host.last == "." && !host.dropLast().contains(".") && !host.contains("/"))
    }

    /// Cleans the model output: limited number of words, up to the end of the sentence.
    /// `typed`: what stands before it since the last space.
    static func extract(_ raw: String, afterSpace: Bool, midWord: Bool, maxWords: Int, cut: Bool, typed: String = "") -> String {
        var s = raw
        if afterSpace {
            guard s.first == " " else { return "" }       // model glued text to the previous word
            s.removeFirst()
        }
        if let nl = s.firstIndex(where: \.isNewline) { s = String(s[..<nl]) }
        // escaped junk like "\n\n\n", markup, code
        if let bad = s.firstIndex(where: { "\\{}<>[]|`*^".contains($0) }) { s = String(s[..<bad]) }
        var out = ""
        var words = 0
        var inWord = midWord && (s.first?.isLetter ?? false)
        var ended = false
        var stoppedEarly = false
        let chars = Array(s)
        /// The character is inside an e-mail address or a link.
        func inAddress(_ i: Int) -> Bool {
            let start = chars[..<i].lastIndex { $0.isWhitespace }
            let end = chars[i...].firstIndex { $0.isWhitespace } ?? chars.count
            return isAddress((start == nil ? typed : "") + String(chars[(start.map { $0 + 1 } ?? 0)..<end]))
        }
        for (i, ch) in chars.enumerated() {
            let isW = ch.isLetter || ch.isNumber || ch == "'" || ch == "’" || ch == "-"
            if isW {
                if !inWord { inWord = true }
            } else if inWord {
                inWord = false
                words += 1
                if words >= maxWords && ch == " " { stoppedEarly = true; break }
            }
            // "_", "=" … are junk or markup, but usual in addresses
            if "#_=~".contains(ch), !inAddress(i) { stoppedEarly = true; break }
            // A dot with a small letter, a digit or a file type in capitals right after it is inside an address, a number or
            // a file name ("site.us", "1.0", "report.PDF"), not the end of the sentence; "?" in a link neither.
            // The last one so far, while more may come: not known yet, left out
            if ch == "." || (ch == "?" || ch == "!") && inAddress(i) {
                let after = chars[(i + 1)...].prefix { $0.isLetter || $0.isNumber }
                if after.isEmpty, i + 1 == chars.count, cut { stoppedEarly = true; break }
                if let f = after.first {
                    let type = (2...5).contains(after.count) && !after.contains { $0.isLowercase }
                    if f.isLowercase || f.isNumber || type || inAddress(i) { out.append(ch); continue }
                    if cut, i + 1 + after.count == chars.count, !after.contains(where: { $0.isLowercase }) { stoppedEarly = true; break }
                }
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
        let least = !isAddress(typed + token(out)) ? 0.6 : 0.4
        guard letters >= 1, Double(letters) / Double(max(1, out.filter { $0 != " " }.count)) > least else { return "" }
        var run = 1, prev: Character? = nil
        for ch in out { run = ch == prev ? run + 1 : 1; prev = ch; if run >= 4 { return "" } }
        return out
    }
}
