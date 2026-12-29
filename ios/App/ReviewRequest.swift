import SwiftUI
import StoreKit

/// Asks for a rating with Apple's own window: after a week of use, once more 3 days or later after that, then never again.
/// Only the app can ask (a keyboard has no way to), so it happens when the app is opened. Apple doesn't tell what the user
/// did in the window, and shows it 3 times a year at most.
struct ReviewRequest: ViewModifier {
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var phase

    static let writeURL = URL(string: "https://apps.apple.com/app/id6840514600?action=write-review")!
    private static let day = 86_400.0
    private static let d = Shared.defaults

    /// "Rate ExoKey" was tapped: no need to ask any more.
    static func rated() { d.set(true, forKey: "reviewOpened") }

    /// The first day of use: the first opening of the app or the first day in the typing statistics, whichever is earlier.
    private static func firstUse(_ now: Date) -> Date {
        if d.object(forKey: "firstOpened") == nil { d.set(now, forKey: "firstOpened") }
        let opened = d.object(forKey: "firstOpened") as? Date ?? now
        guard let s = d.data(forKey: "typingStats"), let book = try? JSONSerialization.jsonObject(with: s) as? [String: Any],
              let first = (book["days"] as? [String: Any])?.keys.min() else { return opened }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return min(opened, f.date(from: first) ?? opened)
    }

    static func isTime(_ now: Date = Date()) -> Bool {
        let start = firstUse(now)
        guard !d.bool(forKey: "reviewOpened") else { return false }
        switch d.integer(forKey: "reviewAsked") {
        case 0: return now.timeIntervalSince(start) >= 7 * day
        case 1: return now.timeIntervalSince(d.object(forKey: "reviewAskedAt") as? Date ?? now) >= 3 * day
        default: return false
        }
    }

    func body(content: Content) -> some View {
        content.task(id: phase) {
            guard phase == .active, Self.isTime() else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            Self.d.set(Self.d.integer(forKey: "reviewAsked") + 1, forKey: "reviewAsked")
            Self.d.set(Date(), forKey: "reviewAskedAt")
            requestReview()
        }
    }
}
