import CoreGraphics
import CoreText
import Foundation

/// Where the caret is at the end of a piece of text when only the box around the whole piece is known.
/// Chromium without "Text metrics" (chrome://accessibility, off again after every browser restart) gives no box
/// for a character, but its text nodes keep real frames. One line: the caret is at the right edge of the frame.
/// Several lines: the text is wrapped again with the font of a one-line piece from the same field; without one
/// there is no answer (guessing the size from the frame alone was off by hundreds of pixels).
/// Test: tools/test/caret/run.sh
enum CaretEstimate {
    struct Style { let font: CTFont; let width: CGFloat; let height: CGFloat }   // width of the sample: wider = more exact

    /// Fonts of web editors (the one whose proportions match the sample is used).
    private static let fonts: [(font: CTFont, em: CGFloat)] =
        ["ArialMT", ".AppleSystemUIFont", "Verdana", "TimesNewRomanPSMT", "Georgia"].map {
            let f = CTFontCreateWithName($0 as CFString, 100, nil)
            return (f, (CTFontGetAscent(f) + CTFontGetDescent(f)) / 100)
        }

    /// Font and size of a one-line piece of text; nil when its frame holds several lines.
    static func style(of text: String, frame: CGRect) -> Style? {
        guard frame.width > 2, frame.height > 2 else { return nil }
        var best: (error: CGFloat, font: CTFont, size: CGFloat)?
        for f in fonts {
            let full = width(line(text, f.font)) / 100
            guard full > 0 else { continue }
            let size = frame.width / full
            let e = abs(frame.height / (size * f.em) - 1)
            if size >= 6, e < 0.45, best == nil || e < best!.error { best = (e, f.font, size) }
        }
        return best.map { Style(font: CTFontCreateCopyWithAttributes($0.font, $0.size, nil, nil), width: frame.width, height: frame.height) }
    }

    /// `node`: text of the piece, the caret is at its end. `missing`: spaces typed after it that it doesn't have yet.
    /// A sample shorter than a few words is not exact enough for several lines.
    /// Returns a zero-width box on the caret's line (same coordinates as `frame`).
    static func caret(node: String, missing: Int, frame: CGRect, style known: Style?) -> CGRect? {
        if let s = style(of: node, frame: frame) {
            return CGRect(x: frame.maxX + CGFloat(missing) * width(line(" ", s.font)), y: frame.minY, width: 0, height: frame.height)
        }
        guard let s = known, s.width > s.height * 8, frame.height > s.height * 1.7, frame.height < 3000 else { return nil }
        // The frame is as wide as the longest line, and wrapping at that width breaks the lines in the same places
        // as the real (unknown) width of the field. The size from a short sample is a few percent off:
        // the right one also makes the longest line exactly as wide as the frame.
        let setter = CTTypesetterCreateWithAttributedString(attributed(node, s.font))
        let length = (node as NSString).length
        var best: (error: CGFloat, last: CGFloat)?
        for step in -15...15 {
            let k = 1 + CGFloat(step) * 0.004
            let room = Double((frame.width + 1) / k)
            var at = 0, lines = 0, last: CGFloat = 0, longest: CGFloat = 0
            while at < length {
                let n = max(1, CTTypesetterSuggestLineBreak(setter, at, room))
                let l = CTTypesetterCreateLine(setter, CFRange(location: at, length: n))
                last = width(l) * k
                longest = max(longest, last - CTLineGetTrailingWhitespaceWidth(l) * k)
                at += n
                lines += 1
            }
            guard lines > 1 else { continue }
            // the line height that follows must be a usual one, or the text was wrapped in a different way
            let height = (frame.height - s.height) / CGFloat(lines - 1) / s.height
            guard height > 0.85, height < 2.2 else { continue }
            let e = abs(longest / frame.width - 1) + abs(k - 1) * 0.1
            if best == nil || e < best!.error { best = (e, last) }
        }
        guard let b = best, b.error < 0.02 else { return nil }
        return CGRect(x: frame.minX + min(b.last, frame.width) + CGFloat(missing) * width(line(" ", s.font)),
                      y: frame.maxY - s.height, width: 0, height: s.height)
    }

    private static func attributed(_ s: String, _ font: CTFont) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
    }
    private static func line(_ s: String, _ font: CTFont) -> CTLine { CTLineCreateWithAttributedString(attributed(s, font)) }
    private static func width(_ l: CTLine) -> CGFloat { CTLineGetTypographicBounds(l, nil, nil, nil) }
}
