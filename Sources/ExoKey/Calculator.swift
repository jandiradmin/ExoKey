import Foundation
#if os(macOS)
import AppKit
import ApplicationServices
#endif

/// Inline calculator: typing "2+2=" appends "4". The maths is SmartCalc (ExoCalc engine); this reads the line.
enum Calculator {
    static let allowed = Set("0123456789+-*/×÷^%()., :")

    #if os(macOS)
    /// Text of the current line before the caret, via Accessibility (sees edits the key buffer can't).
    static func lineBeforeCaret() -> String? {
        guard let e = AXFocus.element(timeout: 0.15) else { return nil }
        var val: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXValueAttribute as CFString, &val) == .success,
              let full = val as? String else { return nil }
        var rr: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXSelectedTextRangeAttribute as CFString, &rr) == .success,
              let r = rr, CFGetTypeID(r) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        AXValueGetValue(r as! AXValue, .cfRange, &range)
        let ns = full as NSString
        guard range.length == 0, range.location > 0, range.location <= ns.length else { return nil }
        let start = max(0, range.location - 300)
        let before = ns.substring(with: NSRange(location: start, length: range.location - start))
        return before.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init)
    }
    #endif
}
