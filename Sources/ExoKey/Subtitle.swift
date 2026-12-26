import AppKit

/// The translation line ("подстрочник"): after a pause in typing, a line under the text shows the paragraph
/// in the other language — Russian / Ukrainian → English; English → corrected English plus its meaning in the
/// user's Cyrillic language. Tab (when no AI suggestion is on screen) or a click replaces the typed paragraph.
final class Subtitle {
    static let shared = Subtitle()

    private let panel: NSPanel
    private let label: NSTextField
    private let bg: NSVisualEffectView
    private var timer: Timer?
    private var task: URLSessionDataTask?
    private var generation = 0

    /// What the line offers to insert, and the typed text it replaces (counted from the caret back).
    private var insert: String?
    private var replaceCount = 0
    private var trailing = ""
    private var replaced = ""     // the paragraph as read: checked again before erasing it
    /// The last answers: the same paragraph is not asked twice.
    private var cache: [String: (main: String?, extra: String?)] = [:]

    var isVisible: Bool { panel.isVisible }
    var canInsert: Bool { isVisible && insert != nil }

    private init() {
        label = NSTextField(wrappingLabelWithString: "")
        label.isSelectable = false
        label.drawsBackground = false
        bg = NSVisualEffectView()
        bg.material = .hudWindow
        bg.state = .active
        bg.appearance = NSAppearance(named: .darkAqua)
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 7
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let root = ClickView()
        root.onClick = { [weak self] in self?.accept() }
        root.addSubview(bg)
        root.addSubview(label)
        panel.contentView = root
    }

    private final class ClickView: NSView {
        var onClick: (() -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
        override func mouseDown(with event: NSEvent) { onClick?() }
    }

    // MARK: Flow

    /// Every key the user typed (code < 0: a key ExoKey swallowed — no new request for our own edits).
    func keyTyped(code: Int64) {
        hide()
        guard code >= 0, Settings.shared.subtitle else { return }
        if let l = LayoutManager.shared.currentLang, l.isCyrillic { Self.native = l }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in self?.run(force: false) }
    }

    /// The hotkey: show the line now (even for one word).
    func showNow() {
        hide()
        run(force: true)
    }

    func hide() {
        timer?.invalidate()
        task?.cancel()
        task = nil
        generation += 1
        insert = nil
        panel.orderOut(nil)
    }

    /// Click position (CGEvent coordinates, top-left origin) is inside the line.
    func contains(_ p: CGPoint) -> Bool {
        guard isVisible else { return false }
        let primaryH = NSScreen.screens.first?.frame.height ?? 0
        return panel.frame.contains(NSPoint(x: p.x, y: primaryH - p.y))
    }

    /// The user's Cyrillic language (the last Cyrillic layout typed in): English is explained in it.
    private static var native: Lang {
        get { Lang(rawValue: UserDefaults.standard.string(forKey: "subtitleNative") ?? "") ?? .ru }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "subtitleNative") }
    }

    private func run(force: Bool) {
        guard Settings.shared.subtitle || force else { return }
        guard Predictor.shared.available, AIModel.shared.state == .ready else { return skip("model not ready") }
        guard let ctx = Predictor.shared.caretContext() else { return skip("no text at the caret") }
        // the paragraph being typed (in a terminal: the prompt)
        let para = ctx.text.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        var body = String(para.drop { $0.isWhitespace })
        if body.count > 600 {
            // a long paragraph: from the first sentence start in its last 600 characters
            let tail = String(body.suffix(600))
            if let r = tail.firstIndex(where: { ".!?…".contains($0) }) { body = String(tail[tail.index(after: r)...].drop { $0.isWhitespace }) }
            else { body = tail }
        }
        let src = body.trimmingCharacters(in: .whitespaces)
        let words = src.split { !$0.isLetter }.count
        guard words >= (force ? 1 : 2), !ctx.inexact else {
            return skip("nothing to translate, words=\(words) inexact=\(ctx.inexact)")
        }
        guard let from = Self.detect(src, layout: LayoutManager.shared.currentLang) else { return skip("no language") }
        // (readContext already made sure the caret is at the end of the line: nothing but spaces after it)
        let before = String(ctx.text.dropLast(para.count).suffix(800)).trimmingCharacters(in: .whitespacesAndNewlines)
        replaceCount = body.count
        replaced = body
        trailing = String(body.reversed().prefix { $0.isWhitespace })
        let anchor = ctx.anchor
        generation += 1
        let gen = generation
        if let hit = cache[src] { show(hit.main, hit.extra, from: from, anchor: anchor); return }
        let started = Date()
        let done: (String?, String?) -> Void = { [weak self] main, extra in
            guard let self = self, gen == self.generation else { return }
            self.cache[src] = (main, extra)
            if self.cache.count > 50 { self.cache.removeAll() }
            if main == nil && extra == nil { self.skip("the model gave nothing") }
            Log.write(String(format: "subtitle: %@ → %d chars in %.1f s", from.rawValue, (main ?? extra ?? "").count, Date().timeIntervalSince(started)))
            self.show(main, extra, from: from, anchor: anchor)
        }
        if from == .en {
            // English: corrected English (insertable, when it differs) + the meaning in the user's language
            ask(Self.correctPrompt(src, before: before), src) { [weak self] fixed in
                guard let self = self, gen == self.generation else { return }
                let changed = fixed.flatMap { Self.same($0, src) ? nil : $0 }
                self.ask(Self.translatePrompt(changed ?? src, from: .en, to: Self.native, before: before), src) { meaning in
                    done(changed, meaning)
                }
            }
        } else {
            ask(Self.translatePrompt(src, from: from, to: .en, before: before), src) { en in done(en, nil) }
        }
    }

    /// Why no line was shown (never the text itself).
    private func skip(_ why: String) { Log.write("subtitle: skip, \(why)") }

    private func ask(_ p: (system: String, user: String), _ src: String, done: @escaping (String?) -> Void) {
        task = AIModel.shared.chat(system: p.system, user: p.user, maxTokens: min(500, src.count / 2 + 60)) { out in
            done(out.map { Self.clean($0, like: src) }.flatMap { $0.isEmpty ? nil : $0 })
        }
    }

    // MARK: Insert

    func accept() {
        guard let text = insert, isVisible else { return }
        let n = replaceCount, tail = trailing, was = replaced
        hide()
        // the text must still be what we translated, right before the caret — or nothing is erased
        guard let now = Predictor.shared.caretContext(), !now.inexact, now.text.hasSuffix(was) else {
            Log.write("subtitle: not inserted, the text changed")
            return
        }
        Injector.backspaces(n)
        Injector.type(text + tail)
        Engine.shared.reset()
        Log.write("subtitle: inserted \(text.count) chars for \(n)")
    }

    // MARK: Panel

    private func show(_ main: String?, _ extra: String?, from: Lang, anchor: CGRect) {
        guard main != nil || extra != nil else { return }
        insert = main
        let dim = NSColor.white.withAlphaComponent(0.5)
        let font = NSFont.systemFont(ofSize: 13)
        let s = NSMutableAttributedString()
        func tag(_ t: String) { s.append(NSAttributedString(string: t + "  ", attributes: [.font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: dim])) }
        if let m = main {
            tag(from == .en ? "EN ✓" : "EN")
            s.append(NSAttributedString(string: m, attributes: [.font: font, .foregroundColor: NSColor.white]))
            s.append(NSAttributedString(string: "  ⇥", attributes: [.font: font, .foregroundColor: dim]))
        }
        if let e = extra {
            if s.length > 0 { s.append(NSAttributedString(string: "\n")) }
            tag(Self.native.short)
            s.append(NSAttributedString(string: e, attributes: [.font: font, .foregroundColor: NSColor.white.withAlphaComponent(0.75)]))
        }
        label.attributedStringValue = s
        // not wider than the field (it covered what stands beside it); a very narrow field: at least 260 pt
        let field = CaretLocator.field(at: anchor)
        let maxW = min(640, max(260, (field?.width ?? 660) - 20))
        label.preferredMaxLayoutWidth = maxW
        let size = label.sizeThatFits(NSSize(width: maxW, height: 1000))
        let w = min(maxW, ceil(size.width)) + 20, h = ceil(size.height) + 12
        let primaryH = NSScreen.screens.first?.frame.height ?? 0
        let screen = NSScreen.screens.first { NSPointInRect(NSPoint(x: anchor.minX, y: primaryH - anchor.midY), $0.frame) }?.visibleFrame
            ?? NSScreen.main?.visibleFrame ?? .zero
        var x = anchor.minX - 60
        var y = primaryH - anchor.maxY - h - 6                  // under the line
        if y < screen.minY { y = primaryH - anchor.minY + 6 }    // no room below: above the line
        if let f = field { x = max(f.minX, min(x, f.maxX - w)) }
        x = max(screen.minX + 4, min(x, screen.maxX - w - 4))
        panel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: false)
        bg.frame = NSRect(x: 0, y: 0, width: w, height: h)
        label.frame = NSRect(x: 10, y: 6, width: w - 20, height: h - 12)
        panel.display()
        panel.orderFrontRegardless()
    }

    // MARK: Language

    static func detect(_ s: String, layout: Lang?) -> Lang? {
        var cyr = 0, lat = 0, uk = 0, ru = 0
        for u in s.lowercased().unicodeScalars {
            switch u.value {
            case 0x0400...0x04FF: cyr += 1
            case 0x61...0x7A: lat += 1
            default: break
            }
            if "іїєґ".unicodeScalars.contains(u) { uk += 1 }
            if "ыэъё".unicodeScalars.contains(u) { ru += 1 }
        }
        if lat > cyr { return .en }
        if cyr == 0 { return nil }
        if uk != ru { return uk > ru ? .uk : .ru }
        if let l = layout, l.isCyrillic { return l }
        return native
    }

    private static func name(_ l: Lang) -> String { ["en": "English", "ru": "Russian", "uk": "Ukrainian"][l.rawValue]! }

    private static func contextBlock(_ before: String) -> String {
        before.isEmpty ? "" : "Earlier text, for context only (do not translate it):\n\"\"\"\n\(before)\n\"\"\"\n\n"
    }

    static func translatePrompt(_ src: String, from: Lang, to: Lang, before: String) -> (system: String, user: String) {
        ("You are a careful translator. You output only the translation, nothing else.",
         "Translate the text from \(name(from)) into natural, grammatical \(name(to)), the way a native speaker would write it. "
         + "Keep the meaning, tone and names. Don't add emoji or anything that is not in the text. Output only the translation.\n\n"
         + contextBlock(before) + "Text:\n\"\"\"\n\(src)\n\"\"\"")
    }

    static func correctPrompt(_ src: String, before: String) -> (system: String, user: String) {
        ("You are a careful English editor. You output only the corrected text, nothing else.",
         "Correct the grammar, articles and word choice of the English text so it reads naturally, the way a native speaker would write it. "
         + "Keep the meaning, tone and length; don't add new ideas. If it is already correct, repeat it unchanged. Output only the text.\n\n"
         + contextBlock(before) + "Text:\n\"\"\"\n\(src)\n\"\"\"")
    }

    /// The model's answer without quotes and notes; no final period when the typed text has none (still typing).
    static func clean(_ raw: String, like src: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for q in ["\"\"\"", "\"", "«", "“"] where t.hasPrefix(q) { t.removeFirst(q.count) }
        for q in ["\"\"\"", "\"", "»", "”"] where t.hasSuffix(q) { t.removeLast(q.count) }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        // emoji the text didn't have (the model likes adding them)
        func isEmoji(_ u: Unicode.Scalar) -> Bool { u.properties.isEmojiPresentation || u.value == 0xFE0F || u.value == 0x200D }
        if !src.unicodeScalars.contains(where: isEmoji) {
            t = String(String.UnicodeScalarView(t.unicodeScalars.filter { !isEmoji($0) })).trimmingCharacters(in: .whitespaces)
        }
        if !src.contains("\n") { t = t.split(separator: "\n").first.map(String.init) ?? t }
        if let last = src.last, !".!?…".contains(last), t.hasSuffix("."), !t.hasSuffix("..") { t.removeLast() }
        return t
    }

    static func same(_ a: String, _ b: String) -> Bool {
        func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        return norm(a) == norm(b)
    }
}
