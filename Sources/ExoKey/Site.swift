import AppKit
import ApplicationServices

/// The web site of the focused field in a browser: "docs.google.com/spreadsheets" — the host and the first part of
/// the path, so Google Sheets and Gmail (mail.google.com/mail) are told apart. nil outside web pages.
enum Site {
    static func current(timeout: Float = 0.15) -> String? {
        guard var e = AXFocus.element(timeout: timeout) else { return nil }
        for _ in 0..<60 {
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(e, kAXRoleAttribute as CFString, &role)
            if (role as? String) == "AXWebArea" {
                var u: CFTypeRef?
                guard AXUIElementCopyAttributeValue(e, kAXURLAttribute as CFString, &u) == .success else { return nil }
                let url = (u as? URL) ?? (u as? String).flatMap(URL.init(string:))
                return url.flatMap(key)
            }
            var p: CFTypeRef?
            guard AXUIElementCopyAttributeValue(e, kAXParentAttribute as CFString, &p) == .success, let v = p,
                  CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
            e = v as! AXUIElement
        }
        return nil
    }

    static func key(_ url: URL) -> String? {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        let h = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let first = url.pathComponents.dropFirst().first ?? ""
        return first.isEmpty ? h : h + "/" + first
    }
}
