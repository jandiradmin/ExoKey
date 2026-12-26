import CoreGraphics
import Foundation

/// A screenshot is being taken (⌘⇧ and a digit: macOS, Shottr, CleanShot…): what ExoKey shows stays on screen, so
/// that it gets into the picture. The shortcut itself, the screenshot app coming to the front and the first click
/// (the start of the selected area) hide nothing; any other key or 15 s end it.
enum Screenshot {
    private static var until = Date.distantPast
    private static let digits: Set<Int64> = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]      // 1…9, 0

    static var active: Bool { Date() < until }

    /// Every key; true for the screenshot shortcut (a shortcut of ExoKey itself on the same keys goes first).
    static func key(_ event: CGEvent) -> Bool {
        let code = event.getIntegerValueField(.keyboardEventKeycode), f = event.flags
        guard digits.contains(code), f.contains(.maskCommand), f.contains(.maskShift), !f.contains(.maskAlternate),
              !Settings.shared.hotkeys.contains(where: { $0.matches(code: UInt16(code), flags: f) }) else {
            until = .distantPast
            return false
        }
        until = Date().addingTimeInterval(15)
        return true
    }

    /// Every click; true for the first one after the shortcut.
    static func click() -> Bool {
        defer { until = .distantPast }
        return active
    }
}
