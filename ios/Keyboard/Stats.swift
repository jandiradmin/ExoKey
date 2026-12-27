import UIKit

/// Typing statistics, kept on this device only: numbers per day and how often each key was pressed.
/// No words and no order of letters, so the text can't be read back from it.
enum Stats {
    struct Day: Codable {
        var words = 0, keys = 0, erased = 0, fixed = 0, undone = 0, picked = 0
        var seconds = 0.0          // time spent typing (pauses over 3 s don't count)
        static func + (a: Day, b: Day) -> Day {
            Day(words: a.words + b.words, keys: a.keys + b.keys, erased: a.erased + b.erased, fixed: a.fixed + b.fixed,
                undone: a.undone + b.undone, picked: a.picked + b.picked, seconds: a.seconds + b.seconds)
        }
        /// Words a minute; nil while there is too little to tell.
        var speed: Int? { seconds >= 20 && words >= 10 ? Int((Double(words) / seconds * 60).rounded()) : nil }
    }
    private struct Book: Codable {
        var days: [String: Day] = [:]
        var older = Day()                 // days over 60 days old, added together
        var letters: [String: Int] = [:]
    }
    private static let key = "typingStats"
    private static var book: Book = KLog.defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Book.self, from: $0) } ?? Book()
    private static var last: CFTimeInterval = 0
    private static var saving = false
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    private static var todayKey = (at: Date.distantPast, key: "")

    /// All calls come from the main thread.
    static func note(_ change: (inout Day) -> Void) {
        let now = Date()
        if now.timeIntervalSince(todayKey.at) > 60 || now < todayKey.at { todayKey = (now, fmt.string(from: now)) }
        change(&book.days[todayKey.key, default: Day()])
        guard !saving else { return }
        saving = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { if saving { save() } }
    }

    static func press(_ letter: String?) {
        let now = CACurrentMediaTime(), gap = now - last
        last = now
        if let l = letter?.lowercased(), l.count == 1, l.first!.isLetter { book.letters[l, default: 0] += 1 }
        note { $0.keys += 1; if gap < 3 { $0.seconds += gap } }
    }

    static func save() {
        saving = false
        if book.days.count > 60 {
            for k in book.days.keys.sorted().dropLast(60) { book.older = book.older + book.days.removeValue(forKey: k)! }
        }
        if let d = try? JSONEncoder().encode(book) { KLog.defaults.set(d, forKey: key) }
    }

    static func reset() { book = Book(); save() }

    /// The sum of `count` days, the last of them `ago` days before today.
    static func sum(_ count: Int, ago: Int = 0) -> Day {
        (ago..<(ago + count)).reduce(Day()) { r, i in
            r + (Calendar.current.date(byAdding: .day, value: -i, to: Date()).flatMap { book.days[fmt.string(from: $0)] } ?? Day())
        }
    }
    static var all: Day { book.days.values.reduce(book.older, +) }
    static func presses(_ letter: String) -> Int { book.letters[letter] ?? 0 }
}

/// The letter keys coloured by how often they are pressed.
final class HeatMap: UIView {
    private let rows: [[String]]
    init(_ lang: KeyboardLang) {
        rows = Layouts.letters(lang).map { $0.compactMap { if case .char(let s) = $0.kind { return s } else { return nil } } }
        super.init(frame: .zero)
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityLabel = tr("Карта нажатий", "Карта натискань", "Key map")
        heightAnchor.constraint(equalToConstant: 118).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        let top = max(1, rows.flatMap { $0 }.map(Stats.presses).max() ?? 1)
        let w = bounds.width / CGFloat(rows.map(\.count).max() ?? 1), h = bounds.height / CGFloat(rows.count)
        for (r, row) in rows.enumerated() {
            let left = (bounds.width - w * CGFloat(row.count)) / 2
            for (i, s) in row.enumerated() {
                let share = sqrt(CGFloat(Stats.presses(s)) / CGFloat(top))
                let f = CGRect(x: left + CGFloat(i) * w, y: CGFloat(r) * h, width: w, height: h).insetBy(dx: 2, dy: 3)
                UIColor.tertiarySystemFill.setFill()
                let p = UIBezierPath(roundedRect: f, cornerRadius: 6)
                p.fill()
                UIColor.systemOrange.withAlphaComponent(share * 0.9).setFill()
                p.fill()
                let a: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 15), .foregroundColor: UIColor.label]
                let size = s.size(withAttributes: a)
                s.draw(at: CGPoint(x: f.midX - size.width / 2, y: f.midY - size.height / 2), withAttributes: a)
            }
        }
    }
}
