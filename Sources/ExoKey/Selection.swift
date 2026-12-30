import AppKit
import ApplicationServices

/// Hotkeys that work on the selected text: change layout (⌃⌥X), change case (⌃⌥R).
enum Selection {
    /// Selected text via Accessibility: nil = the app doesn't tell, "" = nothing selected.
    static func axSelected() -> String? {
        Predictor.shared.enableAccessibility(for: NSWorkspace.shared.frontmostApplication)
        guard let e = AXFocus.element(timeout: 0.15) else { return nil }
        var t: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXSelectedTextAttribute as CFString, &t) == .success
        else { return nil }
        return t as? String
    }

    /// Selection for ⌃⌥X: Accessibility only (a ⌘C probe could grab a whole line in some editors).
    static func read(_ done: @escaping (String?) -> Void) {
        done(axSelected())
    }

    /// Selection for explicit "work on selection" hotkeys: Accessibility, then a ⌘C probe; the clipboard is restored.
    static func readOrCopy(_ done: @escaping (String?) -> Void) {
        if let s = axSelected(), !s.isEmpty { done(s); return }
        copied(wait: 0.15) { text in
            // editors copy the whole line when nothing is selected
            done(text?.hasSuffix("\n") == true ? nil : text)
        }
    }

    /// The selected text with its line breaks: web pages and Electron apps glue the items of a list together
    /// in Accessibility, ⌘C keeps them apart. `ax` = the selection as Accessibility gives it.
    static func withLineBreaks(_ ax: String, _ done: @escaping (String) -> Void) {
        copied(wait: 0.5) { text in
            let c = text?.replacingOccurrences(of: "\r\n", with: "\n")
            let same = c.map { sameText(ax, $0) } ?? false
            Log.write("selection: line breaks ax=\(ax.filter(\.isNewline).count) copy=\(c.map { String($0.filter(\.isNewline).count) } ?? "none") same=\(same)")
            done(same ? c! : ax)
        }
    }

    /// The copy is the same selection: the same letters in the same order. It may have more digits (numbers of a list).
    static func sameText(_ ax: String, _ copy: String) -> Bool {
        guard ax.contains(where: \.isLetter), ax.filter(\.isLetter) == copy.filter(\.isLetter) else { return false }
        var rest = copy.filter(\.isNumber)[...]
        for d in ax where d.isNumber {
            guard let i = rest.firstIndex(of: d) else { return false }
            rest = rest[rest.index(after: i)...]
        }
        return true
    }

    /// What ⌘C gives in the frontmost app (nil = nothing within `wait` seconds); the clipboard is put back.
    private static func copied(wait: TimeInterval, _ done: @escaping (String?) -> Void) {
        let pb = NSPasteboard.general
        let saved: [NSPasteboardItem] = (pb.pasteboardItems ?? []).map { item in
            let n = NSPasteboardItem()
            for t in item.types { if let d = item.data(forType: t) { n.setData(d, forType: t) } }
            return n
        }
        let before = pb.changeCount, end = Date().addingTimeInterval(wait)
        ClipboardHistory.shared.suppress()
        Injector.key(8, flags: .maskCommand)   // ⌘C
        func look() {
            let text = pb.changeCount != before ? pb.string(forType: .string) : nil
            if text == nil, Date() < end {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: look)
                return
            }
            if pb.changeCount != before {
                ClipboardHistory.shared.suppress()
                pb.clearContents()
                if !saved.isEmpty { pb.writeObjects(saved) }
            }
            done(text)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: look)
    }

    /// Pastes text over the selection; the clipboard is put back afterwards.
    static func paste(_ text: String) {
        let pb = NSPasteboard.general
        let saved: [NSPasteboardItem] = (pb.pasteboardItems ?? []).map { item in
            let n = NSPasteboardItem()
            for t in item.types { if let d = item.data(forType: t) { n.setData(d, forType: t) } }
            return n
        }
        ClipboardHistory.shared.suppress()
        pb.clearContents()
        pb.setString(text, forType: .string)
        let mine = pb.changeCount
        Injector.key(9, flags: .maskCommand)   // ⌘V
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard pb.changeCount == mine else { return }     // something newer was copied
            ClipboardHistory.shared.suppress()
            pb.clearContents()
            if !saved.isEmpty { pb.writeObjects(saved) }
        }
    }

    // MARK: layout

    /// Returns false when nothing could be converted (then the caller converts the last word instead).
    @discardableResult
    static func convertLayout(_ s: String) -> Bool {
        let lm = LayoutManager.shared
        let cyr = s.unicodeScalars.filter { (0x400...0x4FF).contains($0.value) }.count
        let lat = s.unicodeScalars.filter { $0.isASCII && CharacterSet.letters.contains($0) }.count
        let from: Lang
        var targets: [Lang]
        if cyr > lat {
            from = s.lowercased().contains(where: { "іїєґ".contains($0) }) && lm.layouts[.uk] != nil ? .uk
                 : (lm.layouts[.ru] != nil ? .ru : .uk)
            targets = [.en]
        } else {
            from = .en
            targets = [Lang.ru, .uk].filter { lm.layouts[$0] != nil }
        }
        guard let fromL = lm.layouts[from] else { return false }
        var best: (lang: Lang, text: String, score: Int)?
        for t in targets {
            guard let toL = lm.layouts[t] else { continue }
            var out = ""
            for ch in s {
                let c = String(ch)
                if let ks = fromL.keystroke(for: c), let r = toL.char(ks) { out += r }
                else if let ks = fromL.keystroke(for: c.lowercased()), let r = toL.char(ks) { out += r.uppercased() }
                else { out += c }
            }
            let words = out.lowercased().split { !$0.isLetter && $0 != "'" }
            let score = words.filter { (Engine.shared.dicts[t]?.freq(String($0)) ?? 0) > 0 }.count
            if best == nil || score > best!.score { best = (t, out, score) }
        }
        guard let b = best, b.text != s else { return false }
        Injector.type(b.text)
        lm.select(b.lang)
        Log.write("selection: layout -> \(b.lang.rawValue) (\(s.count) chars)")
        return true
    }

    // MARK: case

    /// aa → AA → Aa → aa
    static func changeCase() {
        readOrCopy { sel in
            guard let s = sel, !s.isEmpty else { Notifier.show(L.t("notif.noSelection")); return }
            let next: String
            if s == s.lowercased() { next = s.uppercased() }
            else if s == s.uppercased() { next = s.prefix(1).uppercased() + s.dropFirst().lowercased() }
            else { next = s.lowercased() }
            Injector.type(next)
            // keep it selected so the hotkey can be pressed again
            if next.count <= 500 { Injector.key(123, flags: .maskShift, count: next.count) }
            Engine.shared.reset()
            Log.write("selection: case (\(s.count) chars)")
        }
    }
}
