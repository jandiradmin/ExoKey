import Foundation
#if canImport(ExoCalcCore)
import ExoCalcCore
typealias CalcEngine = ExoCalcCore.Engine
typealias CalcLang = ExoCalcCore.Lang
#else
typealias CalcEngine = Engine            // tools/test/calc: ExoCalcCore sources compiled in flat
typealias CalcLang = Lang
#endif

/// Inline calculator on the ExoCalc engine: arithmetic, %, functions, units, currencies, crypto, times, dates,
/// time zones. Finds the expression at the end of a line of ordinary text: "давай купим 1 btc in usd" → "1 btc in usd".
final class SmartCalc {
    static let shared = SmartCalc()

    let rates: RateStore
    private let engine: CalcEngine

    init(cacheURL: URL? = SmartCalc.defaultCache, rates: RateStore? = nil) {
        self.rates = rates ?? RateStore(cacheURL: cacheURL)
        engine = CalcEngine(rates: self.rates)
        var s = CalcSettings()
        s.groupingSeparator = ""          // "24000 UAH": the result goes into ordinary text
        engine.settings = s
    }

    static var defaultCache: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ExoKey", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("rates.json")
    }

    /// `line` = the text before "=" on the current line. Calls `done` on the main queue, nil = not a calculation.
    /// Rates are refreshed first when stale (at most every 4 hours, on "=" only).
    func evaluate(_ line: String, lang: String, done: @escaping (String?) -> Void) {
        L10n.lang = SmartCalc.textLang(line) ?? CalcLang(rawValue: lang) ?? .en
        if rates.isStale, needsRates(line) {
            rates.refresh { [weak self] _ in done(self?.find(line)) }
        } else {
            done(find(line))
        }
    }

    /// Weekday names follow the language of the text, not of the UI: "сьогодні + 30 днів" → "неділя".
    static func textLang(_ line: String) -> CalcLang? {
        let low = line.lowercased()
        if low.contains(where: { "іїєґ".contains($0) }) { return .uk }
        if low.contains(where: { "ыэъё".contains($0) }) { return .ru }
        if low.contains(where: { ("а"..."я").contains(String($0)) }) { return L10n.lang == .uk ? .uk : .ru }
        if low.contains(where: { $0.isASCII && $0.isLetter }) { return .en }
        return nil
    }

    /// Currency words are many (ISO codes, symbols, names in 3 languages): refresh whenever a letter or symbol is there.
    private func needsRates(_ line: String) -> Bool {
        line.contains { $0.isLetter || "$€£₴¥₿".contains($0) }
    }

    /// The longest calculation at the end of `line`.
    func find(_ line: String) -> String? {
        var text = Substring(line)
        // chains "600*2=1200+200=": only after the last "="
        if let i = text.lastIndex(of: "=") { text = text[text.index(after: i)...] }
        // a sentence end ". " / "! " / "? " before the expression: "…=1000. 1200*15%"
        if let r = text.range(of: "[.!?;] ", options: [.regularExpression, .backwards]) { text = text[r.upperBound...] }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.count <= 120 else { return nil }

        // candidate starts: each word start; at most 10 words back
        var starts: [String.Index] = []
        var prevSpace = true
        for i in trimmed.indices {
            let sp = trimmed[i] == " " || trimmed[i] == "\t"
            if !sp && prevSpace { starts.append(i) }
            prevSpace = sp
        }
        starts = Array(starts.suffix(10))

        // 1) starting with a number / sign / bracket / currency sign: longest first ("1 btc in usd", "$20 + €15")
        // 2) starting with a word ("usd in uah", "sqrt(144)", "сегодня + 3 дня"): longest first, up to 5 words
        let numeric = starts.filter { i in let c = trimmed[i]; return c.isNumber || "-+(.,$€£₴¥√π".contains(c) }
        let wordy = starts.suffix(5).filter { trimmed[$0].isLetter }
        for i in numeric + wordy {
            if let r = check(String(trimmed[i...])) { return r }
        }
        return nil
    }

    private func check(_ expr: String) -> String? {
        let e = expr.trimmingCharacters(in: .whitespaces)
        // a bare number is not a calculation ("в 2026 году", "1,500")
        // (isWholeNumber: "½" is a calculation, as "1/2" is)
        if e.allSatisfy({ $0.isWholeNumber || " .,'".contains($0) }) { return nil }
        // phone numbers 050-307-27-27, dates 12/10/2026 — not subtraction / division
        if e.allSatisfy({ $0.isNumber || $0 == "-" || $0 == " " }) && e.filter({ $0 == "-" }).count >= 2 { return nil }
        if e.allSatisfy({ $0.isNumber || $0 == "/" }) && e.filter({ $0 == "/" }).count >= 2 { return nil }
        // "Label: …" is a label in ExoCalc, in text it is just a colon before a word
        if let c = e.firstIndex(of: ":"), e[..<c].contains(where: \.isLetter) { return nil }
        let r = engine.evaluate(Self.plainFractions(e))
        guard r.error == nil, r.warning == nil, let v = r.value, var out = r.display, !out.isEmpty else { return nil }
        // nothing computed: "12 in" → "12 in", "50%" → "50%", "5 kg" → "5 kg"
        let norm = { (s: String) in s.lowercased().filter { !$0.isWhitespace } }
        if norm(out) == norm(e) { return nil }
        if v.kind == .plain, v.unit != nil || v.isPercent, !hasOperation(e) { return nil }
        // decimal comma in, decimal comma out ("2,5*2=" → "5", "10/3" → "3,33")
        if v.kind == .plain, e.contains(","), !e.contains(".") { out = out.replacingOccurrences(of: ".", with: ",") }
        return out
    }

    /// Fractions written as one sign become ordinary ones: "5⅝" → "5 5/8", "¹⁄₁₆" → "1/16" (Unicode's own
    /// decomposition, no list; only these signs: the rest of the text, "″" and "²" too, stays as it is).
    static func plainFractions(_ s: String) -> String {
        let slash: Character = "\u{2044}"
        guard s.contains(where: { $0 == slash || ($0.isNumber && !$0.isWholeNumber) }) else { return s }
        func isSmall(_ c: Character) -> Bool { c.isWholeNumber && !c.isASCII }
        func plain(_ t: String) -> String {
            t.decomposedStringWithCompatibilityMapping.replacingOccurrences(of: String(slash), with: "/")
        }
        var out = ""
        let c = Array(s)
        var i = 0
        while i < c.count {
            var end = i + 1
            var isFraction = false
            if c[i].isNumber, !c[i].isWholeNumber, String(c[i]).decomposedStringWithCompatibilityMapping.contains(slash) {
                isFraction = true
            } else if isSmall(c[i]) {
                var j = i
                while j < c.count, isSmall(c[j]) { j += 1 }
                if j < c.count, c[j] == slash {
                    var k = j + 1
                    while k < c.count, isSmall(c[k]) { k += 1 }
                    if k > j + 1 { isFraction = true; end = k }
                }
            }
            if isFraction {
                if out.last?.isWholeNumber == true { out += " " }
                out += plain(String(c[i..<end]))
            } else {
                out.append(c[i])
            }
            i = end
        }
        return out
    }

    /// Something to do: an operator, a conversion word, a function, a time/date word.
    private func hasOperation(_ e: String) -> Bool {
        if e.dropFirst().contains(where: { "+-*/×÷^%!".contains($0) }) { return true }
        let words = e.lowercased().split(whereSeparator: { !$0.isLetter })
        return words.count >= 2
    }
}
