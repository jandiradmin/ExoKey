import AppKit
import ApplicationServices

/// Position of the text caret in the focused field (Accessibility coordinates, top-left origin).
enum CaretLocator {
    static func caretRect() -> CGRect? {
        Predictor.shared.enableAccessibility(for: NSWorkspace.shared.frontmostApplication)
        guard let e = AXFocus.element(timeout: 0.3) else { return nil }

        var rr: CFTypeRef?
        if AXUIElementCopyAttributeValue(e, kAXSelectedTextRangeAttribute as CFString, &rr) == .success,
           let x = rr, CFGetTypeID(x) == AXValueGetTypeID() {
            var range = CFRange()
            AXValueGetValue(x as! AXValue, .cfRange, &range)
            let loc = range.location
            if loc > 0, previousChar(e, loc) != "\n", let r = bounds(e, CFRange(location: loc - 1, length: 1)) {
                return CGRect(x: r.maxX, y: r.minY, width: 1, height: r.height)
            }
            if let r = bounds(e, CFRange(location: loc, length: 0)) {
                return CGRect(x: r.minX, y: r.minY, width: 1, height: r.height)
            }
        }
        // Chrome / Electron
        var tm: CFTypeRef?
        if AXUIElementCopyAttributeValue(e, "AXSelectedTextMarkerRange" as CFString, &tm) == .success, let tmr = tm {
            var b: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(e, "AXBoundsForTextMarkerRange" as CFString, tmr, &b) == .success,
               let r = rect(b) {
                return CGRect(x: r.minX, y: r.minY, width: 1, height: r.height)
            }
        }
        return nil
    }

    /// Frame of the text piece (AXStaticText inside the focused field) that holds `word`, the last one that does.
    /// Chromium without full accessibility answers every character range with an empty box, but its text nodes
    /// (one per paragraph or line) still have real frames.
    static func textRect(containing word: String) -> CGRect? {
        guard word.count >= 2, let root = AXFocus.element(timeout: 0.15) else { return nil }
        var queue: [(AXUIElement, Int)] = [(root, 0)]
        var found: CGRect?
        var seen = 0
        while !queue.isEmpty, seen < 300 {
            let (e, depth) = queue.removeFirst()
            seen += 1
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(e, kAXRoleAttribute as CFString, &role)
            if (role as? String) == (kAXStaticTextRole as String) {
                var v: CFTypeRef?
                if AXUIElementCopyAttributeValue(e, kAXValueAttribute as CFString, &v) == .success,
                   let s = v as? String, s.range(of: word, options: .caseInsensitive) != nil, let r = frame(e) {
                    found = r                      // keep going: the last match is nearest the caret
                }
                continue
            }
            guard depth < 4 else { continue }
            var ch: CFTypeRef?
            if AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &ch) == .success, let kids = ch as? [AXUIElement] {
                queue += kids.map { ($0, depth + 1) }
            }
        }
        return found
    }

    /// The last one-line piece of text seen in a field: gives the font size for paragraphs of several lines.
    private static var sample: (field: AXUIElement, style: CaretEstimate.Style)?

    /// Caret at the end of the line being typed, worked out from the frames of the text nodes (see CaretEstimate).
    /// For web pages that give no box for a character. `before` / `after`: the field's text around the caret.
    static func estimatedCaret(in field: AXUIElement, before: String, after: String) -> CGRect? {
        func plain(_ s: Substring) -> String {      // a typed space is often U+00A0 in web editors
            String(s.map { $0.isWhitespace ? " " : $0 })
        }
        func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        func spaces(_ s: String) -> Int { s.reversed().prefix { $0 == " " }.count }
        let lines = before.split(separator: "\n", omittingEmptySubsequences: false)
        let typed = plain(lines.last ?? "")
        let end = trimmed(typed)
        guard !end.isEmpty else { return nil }
        if let s = sample, !CFEqual(s.field, field) { sample = nil }

        // text nodes in document order
        let attrs = [kAXRoleAttribute, kAXValueAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute] as CFArray
        let deadline = Date().addingTimeInterval(0.08)
        var stack = [field], found: [(text: String, frame: CGRect)] = [], seen = 0
        var widest: CaretEstimate.Style?
        while let e = stack.popLast() {
            seen += 1
            // a huge letter: no answer is better than a place in the wrong paragraph
            guard seen < 500, Date() < deadline else { return nil }
            var out: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(e, attrs, AXCopyMultipleAttributeOptions(), &out) == .success,
                  let v = out as? [AnyObject], v.count == 5 else { continue }
            if (v[0] as? String) == (kAXStaticTextRole as String) {
                guard let t = v[1] as? String, CFGetTypeID(v[2]) == AXValueGetTypeID(), CFGetTypeID(v[3]) == AXValueGetTypeID() else { continue }
                var p = CGPoint.zero, s = CGSize.zero
                guard AXValueGetValue(v[2] as! AXValue, .cgPoint, &p), AXValueGetValue(v[3] as! AXValue, .cgSize, &s) else { continue }
                let text = plain(Substring(t)), f = CGRect(origin: p, size: s)
                guard !trimmed(text).isEmpty else { continue }
                found.append((text, f))
                if let st = CaretEstimate.style(of: text, frame: f), st.width > widest?.width ?? 0 { widest = st }
            } else if let kids = v[4] as? [AXUIElement] {
                stack += kids.reversed()
            }
        }

        // the widest piece on the page now (the zoom may have changed); the older one only when a new one is too short
        if let w = widest, w.width > w.height * 8 || sample == nil { sample = (field, w) }

        // the node with the end of the line; the same words may also stand in other lines: count them from the end
        let matches = found.filter { end.hasSuffix(trimmed($0.text)) }
        guard let longest = matches.map({ trimmed($0.text).count }).max() else { return nil }
        let same = matches.filter { trimmed($0.text).count == longest }
        let key = trimmed(same[0].text)
        let below = after.split(separator: "\n").filter { trimmed(plain($0)).hasSuffix(key) }.count
        guard below < same.count else { return nil }
        let node = same[same.count - 1 - below]
        return CaretEstimate.caret(node: node.text, missing: max(0, spaces(typed) - spaces(node.text)), frame: node.frame, style: sample?.style)
    }

    private static func frame(_ e: AXUIElement) -> CGRect? {
        var pos: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &pos) == .success,
              AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &size) == .success,
              let pv = pos, let sv = size else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(pv as! AXValue, .cgPoint, &p)
        AXValueGetValue(sv as! AXValue, .cgSize, &s)
        guard s.width > 2, s.height > 2 else { return nil }
        return CGRect(origin: p, size: s)
    }

    /// Right edge of the place where text can stand on the caret's line: the field, or the window when the field's
    /// own frame can't be right (some editors focus a tiny hidden field away from the text).
    static func rightEdge(at caret: CGRect) -> CGFloat? {
        guard let e = AXFocus.element(timeout: 0.1) else { return nil }
        var edge: CGFloat?
        var w: CFTypeRef?
        if AXUIElementCopyAttributeValue(e, kAXWindowAttribute as CFString, &w) == .success, let v = w,
           CFGetTypeID(v) == AXUIElementGetTypeID(), let f = frame(v as! AXUIElement), f.maxX > caret.maxX { edge = f.maxX }
        if let f = frame(e), f.width >= 60, f.insetBy(dx: -4, dy: -4).contains(CGPoint(x: caret.midX, y: caret.midY)) {
            edge = min(edge ?? f.maxX, f.maxX)
        }
        return edge
    }

    /// Frame of the focused input field (fallback when the caret can't be located).
    static func fieldRect() -> CGRect? {
        guard let e = AXFocus.element(timeout: 0.15) else { return nil }
        var pos: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &pos) == .success,
              AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &size) == .success,
              let pv = pos, let sv = size else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(pv as! AXValue, .cgPoint, &p)
        AXValueGetValue(sv as! AXValue, .cgSize, &s)
        guard s.width > 20, s.height > 8, s.height < 600 else { return nil }
        return CGRect(origin: p, size: s)
    }

    private static func previousChar(_ e: AXUIElement, _ loc: Int) -> String? {
        var r = CFRange(location: loc - 1, length: 1)
        guard let rv = AXValueCreate(.cfRange, &r) else { return nil }
        var s: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(e, kAXStringForRangeParameterizedAttribute as CFString, rv, &s) == .success else { return nil }
        return s as? String
    }

    private static func bounds(_ e: AXUIElement, _ range: CFRange) -> CGRect? {
        var r = range
        guard let rv = AXValueCreate(.cfRange, &r) else { return nil }
        var b: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(e, kAXBoundsForRangeParameterizedAttribute as CFString, rv, &b) == .success else { return nil }
        return rect(b)
    }

    private static func rect(_ v: CFTypeRef?) -> CGRect? {
        guard let v = v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        guard AXValueGetValue(v as! AXValue, .cgRect, &r), r.height > 2, r.height < 200 else { return nil }
        return r
    }
}
