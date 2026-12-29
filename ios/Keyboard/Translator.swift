import UIKit
import Translation

/// The translation line: Russian ↔ English with Apple's on-device translation (iOS 26+). The languages are
/// downloaded in the ExoKey app (a keyboard can't show the download sheet); nothing leaves the phone.
final class Translator {
    static let shared = Translator()

    enum Outcome { case text(String), needsDownload, unavailable }

    private var sessions: [String: AnyObject] = [:]

    /// Text in any other language goes to English; English to the first Cyrillic language switched on.
    static func target(for text: String) -> (from: String, to: String) {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        let cyr = letters.filter { (0x400...0x4FF).contains($0.value) }.count
        if cyr * 2 >= letters.count { return (KeyboardLang.of(text) == .uk ? "uk" : "ru", "en") }
        if !KeyboardLang.current.isCyrillic, KeyboardLang.current != .en { return (KeyboardLang.current.rawValue, "en") }
        return ("en", (KeyboardLang.enabled.first(where: \.isCyrillic) ?? .ru).rawValue)
    }

    func translate(_ text: String) async -> Outcome {
        guard #available(iOS 26.0, *) else { return .unavailable }
        let (from, to) = Self.target(for: text)
        let src = Locale.Language(identifier: from), dst = Locale.Language(identifier: to)
        switch await LanguageAvailability().status(from: src, to: dst) {
        case .installed: break
        case .supported: return .needsDownload
        default: return .unavailable
        }
        let key = from + to
        let s = (sessions[key] as? TranslationSession) ?? TranslationSession(installedSource: src, target: dst)
        sessions[key] = s
        do {
            let r = try await s.translate(text)
            return .text(r.targetText)
        } catch {
            KLog.write("translate: error \(error)")
            sessions[key] = nil
            return .unavailable
        }
    }
}

/// The line above the suggestions: the translation of the paragraph being typed; a tap puts it in place of the paragraph.
final class TranslationStrip: UIControl {
    static let height: CGFloat = 40
    private let text = UILabel()
    private let lang = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.secondarySystemBackground.withAlphaComponent(0.6)
        lang.font = .systemFont(ofSize: 11, weight: .semibold)
        lang.textColor = .secondaryLabel
        text.font = .systemFont(ofSize: 14)
        text.numberOfLines = 2
        text.lineBreakMode = .byTruncatingHead       // the end of the paragraph is what was just typed
        addSubview(lang)
        addSubview(text)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// `stale`: the text was changed after this translation (shown dimmed until the new one comes).
    func show(_ s: String?, tag t: String = "", stale: Bool = false, hint: Bool = false) {
        text.text = s
        lang.text = t
        text.textColor = hint ? .secondaryLabel : stale ? .tertiaryLabel : .label
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        lang.sizeToFit()
        lang.frame = CGRect(x: 10, y: (bounds.height - lang.frame.height) / 2, width: lang.frame.width, height: lang.frame.height)
        let x = lang.text?.isEmpty == false ? lang.frame.maxX + 8 : 10
        text.frame = CGRect(x: x, y: 2, width: bounds.width - x - 10, height: bounds.height - 4)
    }
}
