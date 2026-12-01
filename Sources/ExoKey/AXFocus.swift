import AppKit
import ApplicationServices

enum AXFocus {
    /// The focused UI element. The system-wide query fails in some apps (Claude desktop answers it with
    /// kAXErrorCannotComplete) while the frontmost application itself still reports its focused element.
    static func element(timeout: Float) -> AXUIElement? {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, timeout)
        var f: CFTypeRef?
        if AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &f) == .success,
           let v = f, CFGetTypeID(v) == AXUIElementGetTypeID() { return (v as! AXUIElement) }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        var g: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &g) == .success,
              let v = g, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
}
