import AppKit
import ApplicationServices
import Carbon

final class SpellFix {
    static let shared = SpellFix()
    private var indexes: [Lang: SpellIndex] = [:]
    private let queue = DispatchQueue(label: "exokey.spell", qos: .userInitiated)
    private var loading = false

    // offer (plaque) state
    private(set) var offer: (orig: String, fix: String, boundary: String)?
    /// The offer is in another layout: switch to it on accept
    private var offerLang: Lang?
    private var generation = 0
    /// Letters typed after the finished word (the next word in progress); nil = tracking stopped
    private var typedAfter: String?
    private var autoHide: DispatchWorkItem?
    // last applied fix, for ⌃⌥Z
    private var applied: (orig: String, fix: String, boundary: String)?
    private var keysSinceApply = 0
    /// After a replacement made without asking: its layout and the letters typed after it (nil = Backspace is just Backspace)
    private var autoLang: Lang?
    private var typedSince: String?
    /// Shortcuts: the other expansions (Tab again takes the next), the words finished in a row with their
    /// boundaries ("и тд"), and the letters typed after the last finished word when the next key came
    private var abbrevRest: [String] = []
    private var recent: [(word: String, boundary: String)] = []
    private var lastTypedAfter: String?
    private var appliedAbbrev = false

    private let panel: NSPanel
    private let label: NSTextField
    private let bg: NSVisualEffectView

    var isOffering: Bool { offer != nil && panel.isVisible }

    private init() {
        label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = NSColor(white: 0.95, alpha: 1)
        bg = NSVisualEffectView()
        bg.material = .hudWindow
        bg.state = .active
        bg.appearance = NSAppearance(named: .darkAqua)
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 6
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let root = NSView()
        root.addSubview(bg)
        root.addSubview(label)
        panel.contentView = root
    }

    /// Builds indexes in the background (first use or app start).
    func warmUp() {
        guard !loading, Settings.shared.spellMode > 0 else { return }
        loading = true
        let dicts = Engine.shared.dicts
        queue.async {
            for l in Lang.allCases {
                guard let d = dicts[l] else { continue }
                let ix = SpellIndex(lang: l)
                ix.build(d)
                DispatchQueue.main.async { self.indexes[l] = ix; self.forgetTypos() }
            }
        }
    }

    /// A word of the dictionary or one the user added; "по-моему": every part of it. Not a typo or a word not learned yet.
    func isKnown(_ word: String, _ lang: Lang) -> Bool {
        if UserStore.shared.isWord(word, lang) { return true }
        let f = Engine.shared.dicts[lang]?.freq(word) ?? 0
        if f > 0, f >= 2000 || indexes[lang]?.isUnverified(word) != true { return true }
        let parts = word.split(separator: "-").map(String.init)
        return parts.count > 1 && parts.allSatisfy { isKnown($0, lang) }
    }

    /// Once: typos that earlier versions wrote down (as candidates, word counts, phrases) go away.
    private func forgetTypos() {
        let key = "typosForgotten"
        guard !UserDefaults.standard.bool(forKey: key), indexes.count == Engine.shared.dicts.count else { return }
        UserDefaults.standard.set(true, forKey: key)
        let n = UserStore.shared.forget(entry: { e in
            e.source == .learned && (e.kind == .candidate && self.indexes[e.lang]?.looksLikeTypo(e.word) == true
                || e.kind == .phrase && !e.word.split(separator: " ").allSatisfy { self.isKnown(String($0), e.lang) })
        }, counter: { k in
            let p = k.split(separator: ":", maxSplits: 2).map(String.init)
            guard p.count == 3, ["uw", "ub", "p"].contains(p[0]), let l = Lang(rawValue: p[1]) else { return false }
            return !p[2].split(separator: " ").allSatisfy { self.isKnown(String($0), l) }
        })
        Log.write("learn: forgot \(n.entries) entries and \(n.counters) counters with typos")
    }

    /// Before an unknown word is learned. ALL CAPS abbreviations have no spelling to compare. The answer comes on the main thread.
    func looksLikeTypo(_ word: String, _ lang: Lang, abbreviation: Bool, _ done: @escaping (Bool) -> Void) {
        if abbreviation || Settings.shared.spellMode == 0 { done(false); return }      // no typo check, no index
        guard let ix = indexes[lang] else { warmUp(); done(true); return }      // can't tell yet: not learned this time
        queue.async {
            let typo = ix.looksLikeTypo(word)
            DispatchQueue.main.async { done(typo) }
        }
    }

    // MARK: decision

    /// The word in lowercase and its frequency when it may be a typo; nil for real words and the user's own.
    private func suspect(_ typed: String, _ lang: Lang) -> (word: String, freq: Int)? {
        guard let ix = indexes[lang], ix.ready else { return nil }
        let lower = TextNorm.normalize(typed, lang)
        guard lower.count >= 3, lower.allSatisfy({ TextNorm.isLetter($0, lang) || $0 == "-" || $0 == "'" }) else { return nil }
        if UserStore.shared.isWord(lower, lang) || UserStore.shared.isException(lower, lang) { return nil }
        // the user brought it back after a correction: meant so
        if UserStore.shared.count(Self.keepKey(lower, lang)) > 0 { return nil }
        let wf = Engine.shared.dicts[lang]?.freq(lower) ?? 0
        // a real word stays; a frequency-list word unknown to Hunspell may be a typo
        return wf > 0 && (!ix.isUnverified(lower) || wf >= 2000) ? nil : (lower, wf)
    }

    private static func keepKey(_ word: String, _ lang: Lang) -> String { "keep:\(lang.rawValue):\(word)" }

    /// What the word may have been: the typed one first, then the likeliest. Runs on the spell queue.
    private func options(_ typed: String, _ lang: Lang) -> (list: [String], rare: Bool)? {
        guard let ix = indexes[lang], let (lower, wf) = suspect(typed, lang) else { return nil }
        var list = [lower] + SpellChoice.ranked(lower, ix.candidates(for: lower), lang)
        if let s = split(lower, lang) { list.append(s.fix) }
        return list.count > 1 ? (list, wf > 0) : nil
    }

    /// Correction for a finished word as typed (with case), or nil. Runs on the spell queue.
    private func correction(_ typed: String, _ lang: Lang) -> String? {
        guard let ix = indexes[lang], let (lower, wf) = suspect(typed, lang),
              let (d, cand, cf) = ix.best(for: lower) else { return nil }
        if wf > 0 && cf < wf * 100 { return nil }
        if d >= 3 && cf < 50 { return nil }
        // keep the case the user typed
        var out = cand
        if typed == typed.uppercased() && typed.count > 1 { out = cand.uppercased() }
        else if typed.first?.isUppercase == true || NameCase.shared.isName(cand, lang) { out = NameCase.capitalize(cand) }
        return out == typed ? nil : out
    }

    /// Case of the typed word on a candidate ("Ghbdtn" → "Привет", "HELLO").
    private func withCase(_ cand: String, typed: String, _ lang: Lang) -> String {
        if typed == typed.uppercased() && typed.count > 1 { return cand.uppercased() }
        if typed.first?.isUppercase == true || NameCase.shared.isName(cand, lang) { return NameCase.capitalize(cand) }
        return cand
    }

    /// Two words typed without a space ("междумир" → "между мир"): both halves common, verified words.
    private func split(_ w: String, _ lang: Lang) -> (fix: String, freq: Int)? {
        guard let d = Engine.shared.dicts[lang], let ix = indexes[lang] else { return nil }
        let a = Array(w)
        guard a.count >= 5 else { return nil }
        var best: (String, Int)?
        for i in 2...(a.count - 2) {
            let l = String(a[..<i]), r = String(a[i...])
            guard !ix.isUnverified(l), !ix.isUnverified(r) else { continue }
            let f = min(d.freq(l), d.freq(r))
            if f >= 10000, best.map({ f > $0.1 }) ?? true { best = (l + " " + r, f) }
        }
        return best
    }

    /// The same keys read in every layout, none of them a word: the closest common word (or two words run together)
    /// in any layout. "vt;levbh" (Russian typed with the English layout and a missed space) → "между мир".
    /// A made-up word gets just its other layout when it reads like that language and not like the typed one
    /// ("Gjhytnehfgn" → "Порнетурапт"; "kubectl", "nginx" read like English and stay).
    /// Equal distance: the layout the word was typed in wins.
    private func anyLayoutCorrection(_ texts: [Lang: String], typedLang: Lang) -> (fix: String, lang: Lang)? {
        let dicts = Engine.shared.dicts
        func lettersOnly(_ w: String, _ l: Lang) -> Bool { w.allSatisfy { TextNorm.isLetter($0, l) || $0 == "-" || $0 == "'" } }
        let typedLower = TextNorm.normalize(texts[typedLang] ?? "", typedLang)
        // "vt;levbh" has a non-letter: no word of the typed language at all
        let typedPlaus = lettersOnly(typedLower, typedLang) ? (indexes[typedLang]?.plausibility(typedLower) ?? 1) : 0
        let implausible = typedPlaus <= 0.6
        var best: (d: Int, f: Int, fix: String, lang: Lang)?
        for (lang, text) in texts {
            let lower = TextNorm.normalize(text, lang)
            guard lower.count >= 3, lettersOnly(lower, lang) else { continue }
            // a word in some layout, or one the user knows: not for this rule
            if (dicts[lang]?.freq(lower) ?? 0) > 0 || UserStore.shared.isWord(lower, lang)
                || UserStore.shared.isException(lower, lang) { return nil }
            guard let ix = indexes[lang], ix.ready else { continue }
            var opts: [(d: Int, f: Int, fix: String)] = []
            if let (d, cand, cf) = ix.best(for: lower) {
                // another layout: a common word, one letter off (two in long words); short pieces like "utf"
                // read as a word in another layout too easily. Letters that read like no word of the typed
                // language: a far match there is a guess, not a fix
                let ok = lang == typedLang ? !(d >= 3 && cf < 50) && !(implausible && d >= 2)
                    : lower.count >= 5 && cf >= 1000 && (d == 1 || d == 2 && lower.count >= 8)
                if ok { opts.append((d, cf, withCase(cand, typed: text, lang))) }
            }
            if lang == typedLang || lower.count >= 5, let s = split(lower, lang) { opts.append((1, s.freq, withCase(s.fix, typed: text, lang))) }
            // no word anywhere: the same letters in the layout they read naturally in, as typed
            if lang != typedLang, implausible, lower.count >= 5, ix.plausibility(lower) >= 0.95 { opts.append((2, 0, text)) }
            for o in opts {
                let better: Bool
                if let b = best {
                    if o.d != b.d { better = o.d < b.d }
                    else if (lang == typedLang) != (b.lang == typedLang) { better = lang == typedLang }
                    else { better = o.f > b.f }
                } else { better = true }
                if better { best = (o.d, o.f, o.fix, lang) }
            }
        }
        guard let b = best, let typed = texts[typedLang], b.fix != typed else { return nil }
        return (b.fix, b.lang)
    }

    // MARK: entry points from Engine

    /// Word finished with a space or punctuation. Mode 1: offer a plaque; mode 2: replace right away when the model is
    /// sure (`mayReplace`: nothing else speaks against it), else offer. `before`: the sentence up to the word.
    /// `others`: the same keys in the other active layouts. A word that is no word in any layout may be a typo in
    /// another one ("vt;levbh" → "между мир"): that is only offered, and Tab also switches the layout.
    /// `afterReturn`: the word ended a line. In a chat Return sent it, so it is offered only if it is still in the
    /// field, and Tab replaces it there by its position (never by erasing back over the line break).
    func wordFinished(_ typed: String, lang: Lang, boundary: String, others: [Lang: String] = [:], afterReturn: Bool = false,
                      before: String = "", mayReplace: Bool = false) {
        let mode = Settings.shared.spellMode
        guard mode > 0, !Engine.shared.formula, !Snippets.shared.isAsking else { return }
        if indexes.isEmpty { warmUp(); return }
        generation += 1
        typedAfter = ""
        let gen = generation
        queue.async {
            var texts = others
            texts[lang] = typed
            let any = others.isEmpty ? nil : self.anyLayoutCorrection(texts, typedLang: lang)
            let cross = any.map { $0.lang != lang } ?? false
            // the dictionary's own answer: another layout, a word after Return, no model
            let byDictionary = { (cross ? any!.fix : self.correction(typed, lang) ?? any?.fix) }
            guard !cross, !afterReturn, AIModel.shared.state == .ready else {
                guard let fix = byDictionary() else { return }
                DispatchQueue.main.async { self.show(typed, fix, gen, boundary, cross ? any!.lang : nil, lang, afterReturn) }
                return
            }
            guard let o = self.options(typed, lang) else { return }
            let copied = ClipboardHistory.shared.contains(word: o.list[0])     // written so in something copied: a name, a term
            let prompt = SpellChoice.prompt(before: before, typed: typed, options: o.list)
            AIModel.shared.choose(prompt, count: o.list.count) { p in
                guard gen == self.generation else { return }
                guard let p else {
                    Log.write("spell: no answer from the model")
                    self.queue.async {
                        guard let fix = byDictionary() else { return }
                        DispatchQueue.main.async { self.show(typed, fix, gen, boundary, nil, lang, false) }
                    }
                    return
                }
                switch SpellChoice.verdict(typed: o.list[0], options: o.list, p: p, rare: o.rare, lang) {
                case .keep: Log.write("spell: the model keeps the word" + Log.words(typed))
                case .offer(let w): self.show(typed, self.withCase(w, typed: typed, lang), gen, boundary, nil, lang, false)
                case .replace(let w):
                    let fix = self.withCase(w, typed: typed, lang)
                    let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
                    // code editors and terminals: a changed name breaks the code
                    if mode == 2, mayReplace, !copied, !Settings.shared.aiExcludedApps.contains(app),
                       let after = self.typedAfter, after == Engine.shared.wordOnScreen {
                        self.replaceByItself(typed, fix, boundary, after, lang)
                    } else { self.show(typed, fix, gen, boundary, nil, lang, false) }
                }
            }
        }
    }

    private func replaceByItself(_ typed: String, _ fix: String, _ boundary: String, _ after: String, _ lang: Lang) {
        guard fix != typed else { return }
        Injector.backspaces(typed.count + boundary.count + after.count)
        Injector.type(fix + boundary + after)
        Predictor.shared.noteInserted(fix + boundary + after, erased: typed.count + boundary.count + after.count)
        applied = (typed, fix, boundary)
        appliedAbbrev = false
        keysSinceApply = 0
        autoLang = lang
        typedSince = after
        UserStore.shared.unlearn(TextNorm.normalize(typed, lang), lang)
        Engine.shared.wordReplaced(typed, fix, lang)
        Stats.add(.spellAccepted)
        Log.write("spell: auto after=\(after.count)" + Log.words("\(typed) → \(fix)"))
        Predictor.shared.hide()
        Predictor.shared.schedule()
    }

    /// A click, an arrow, another field: Backspace there has nothing to do with the last replacement, and an answer
    /// of the model still on its way must not change the text there.
    func caretElsewhere() { typedSince = nil; autoLang = nil; generation += 1 }

    /// Backspace right after a replacement, or after erasing back to it: the user's word returns and is left alone from now on.
    private func bringBack() {
        guard let a = applied, let lang = autoLang, let since = typedSince else { return }
        applied = nil; autoLang = nil; typedSince = nil
        Injector.backspaces(a.fix.count + a.boundary.count + since.count)
        Injector.type(a.orig + a.boundary + since)
        Predictor.shared.noteInserted(a.orig + a.boundary + since, erased: a.fix.count + a.boundary.count + since.count)
        let w = TextNorm.normalize(a.orig, lang)
        _ = UserStore.shared.bump(Self.keepKey(w, lang))
        _ = UserStore.shared.bump("seen:\(lang.rawValue):\(w)")
        Stats.add(.spellUndone)
        Log.write("spell: brought back with Backspace" + Log.words(a.orig))
    }

    /// The plaque, unless the user typed further.
    private func show(_ typed: String, _ fix: String, _ gen: Int, _ boundary: String, _ other: Lang?, _ lang: Lang, _ afterReturn: Bool) {
        let cross = other != nil
        guard gen == self.generation, self.typedAfter != nil, fix != typed else { return }
        if afterReturn {
            guard let rv = self.wordBeforeLineBreak(typed) else {
                Log.write("spell: the word is no longer in the field after Return — nothing offered"); return
            }
            // the app's capital letter stays
            let fix = rv.shown.first?.isUppercase == true && fix.first?.isLowercase == true ? NameCase.capitalize(fix) : fix
            self.offer = (rv.shown, fix, "")
            self.offerLang = other
            self.revisit = (rv.element, rv.range, fix)
            let placed = self.showPanel(fix)
            Stats.add(.spellShown)
            Log.write("spell: offered after Return (\(placed))" + (cross ? " \(lang.rawValue)→\(other!.rawValue)" : "") + Log.words("\(typed) → \(fix)"))
        } else {
            self.offer = (typed, fix, boundary)
            self.offerLang = other
            let placed = self.showPanel(fix)
            Stats.add(.spellShown)
            Log.write("spell: offered (\(placed))" + (cross ? " \(lang.rawValue)→\(other!.rawValue)" : "") + Log.words("\(typed) → \(fix)") + " app=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "-")")
        }
    }

    /// The focused field still has `word` right before a line break at the caret (Return made a new line):
    /// its position, for replacing it in place.
    private func wordBeforeLineBreak(_ word: String) -> (element: AXUIElement, range: CFRange, shown: String)? {
        guard let e = AXFocus.element(timeout: 0.15) else { return nil }
        var val: CFTypeRef?, rr: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXValueAttribute as CFString, &val) == .success, let text = val as? String,
              AXUIElementCopyAttributeValue(e, kAXSelectedTextRangeAttribute as CFString, &rr) == .success,
              let r = rr, CFGetTypeID(r) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        AXValueGetValue(r as! AXValue, .cfRange, &range)
        let ns = text as NSString
        let w = (word as NSString).length
        // "<word>\n" or "<word>\r\n" (or an auto-indent after it) right before the caret
        guard range.length == 0, range.location <= ns.length else { return nil }
        var end = range.location
        while end > 0, let u = UnicodeScalar(ns.character(at: end - 1)), u == " " || u == "\t" { end -= 1 }
        var breaks = 0
        while end > 0, let u = UnicodeScalar(ns.character(at: end - 1)), CharacterSet.newlines.contains(u), breaks < 2 { end -= 1; breaks += 1 }
        // compared ignoring case: the app may have capitalized it (TextEdit, Notes at the start of a line)
        guard breaks > 0, end >= w else { return nil }
        let shown = ns.substring(with: NSRange(location: end - w, length: w))
        guard shown.lowercased() == word.lowercased() else { return nil }
        return (e, CFRange(location: end - w, length: w), shown)
    }

    /// Every key. Letters of the next word keep the plaque; Tab accepts, Esc hides, anything else ends it.
    /// Returns true if the key was used.
    func keyDown(code: UInt16, flags: CGEventFlags, char: String?) -> Bool {
        keysSinceApply += 1
        let plain = flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty
        if autoLang != nil, let since = typedSince {
            if plain, code == 51 {
                if keysSinceApply == 1 || since.isEmpty { bringBack(); dismiss(); return true }
                typedSince!.removeLast()
            } else if plain, let c = char, c.count == 1, c.first!.isLetter { typedSince! += c }
            else if !Settings.shared.hkUndo.matches(code: code, flags: flags) { caretElsewhere() }
        }
        // Tab / Esc belong to the AI suggestion when one is on screen: accepting a typo fix instead of the phrase
        // the user is looking at was confusing (and a revisited-word fix could replace the wrong text)
        if isOffering && plain && !flags.contains(.maskShift) && !Predictor.shared.isVisible {
            if code == 48 { accept(); return true }
            if code == 53 { dismiss(); return true }
        }
        if typedAfter != nil, plain, let c = char, c.count == 1, let ch = c.first,
           ch.isLetter || ch == "'" || ch == "-" {
            typedAfter! += c                                   // typing the next word: keep the offer
            return false
        }
        if typedAfter != nil, plain, code == 51, let t = typedAfter, !t.isEmpty {
            typedAfter!.removeLast()
            return false
        }
        lastTypedAfter = typedAfter
        generation += 1
        dismiss()
        return false
    }

    /// Every finished word (space or punctuation after it), as it is on screen: a shortcut from the user's list is
    /// offered on the plaque in place of any typo hint.
    func abbreviation(_ word: String, boundary: String) {
        // the words before count only if typed right before this one (nothing else between)
        if lastTypedAfter?.lowercased() != word.lowercased() { recent = [] }
        lastTypedAfter = nil
        defer {
            recent.append((word, boundary))
            if recent.count > 3 { recent.removeFirst() }
        }
        let table = Settings.shared.abbrevTable
        guard !table.isEmpty, !Engine.shared.formula, !Snippets.shared.isAsking, let m = Abbreviations.match(word, previous: recent.map(\.word), in: table) else {
            if typedAfter == nil { typedAfter = "" }
            return
        }
        let orig = recent.suffix(m.words - 1).map { $0.word + $0.boundary }.joined() + word
        generation += 1                 // a typo check still running for this word is dropped
        revisit = nil
        typedAfter = ""
        offer = (orig, m.expansions[0], boundary)
        offerLang = nil
        abbrevRest = Array(m.expansions.dropFirst())
        let placed = showPanel(m.expansions[0], more: abbrevRest)
        Log.write("abbrev: offered (\(placed)) words=\(m.words) variants=\(m.expansions.count)")
    }

    func dismiss() {
        abbrevRest = []
        revisit = nil
        offer = nil
        offerLang = nil
        typedAfter = nil
        autoHide?.cancel()
        panel.orderOut(nil)
    }

    private func accept() {
        if revisit != nil {
            let lang = offerLang, after = typedAfter ?? ""
            // never falls back to erasing: the caret may be anywhere in the text
            if acceptRevisit(), let l = lang, after.isEmpty { LayoutManager.shared.select(l) }
            dismiss()
            return
        }
        guard let o = offer else { return }
        let after = typedAfter ?? ""
        let lang = offerLang
        let rest = abbrevRest
        dismiss()
        // erase "<typo><boundary><next word so far>", type it back fixed
        Injector.backspaces(o.orig.count + o.boundary.count + after.count)
        Injector.type(o.fix + o.boundary + after)
        applied = (o.orig, o.fix, o.boundary)
        autoLang = nil; typedSince = nil
        for l in Lang.allCases { UserStore.shared.unlearn(TextNorm.normalize(o.orig, l), l) }
        keysSinceApply = 0
        Stats.add(.spellAccepted)
        // the fix is in another layout and nothing of the next word is typed yet: continue in that layout
        if let l = lang, after.isEmpty { LayoutManager.shared.select(l) }
        appliedAbbrev = !rest.isEmpty || Settings.shared.abbrevTable[o.orig.split(separator: " ").last.map { $0.lowercased() } ?? ""] != nil
        Log.write("spell: accepted" + Log.words("\(o.orig) → \(o.fix)"))
        // a shortcut with more expansions: Tab again puts the next one in place of this one
        if let next = rest.first {
            offer = (o.fix, next, o.boundary)
            abbrevRest = Array(rest.dropFirst()) + [o.fix]
            typedAfter = after
            generation += 1
            showPanel(next)
        }
    }

    private func replace(orig: String, fix: String, boundary: String) {
        Injector.backspaces(orig.count + boundary.count)
        Injector.type(fix + boundary)
        applied = (orig, fix, boundary)
        autoLang = nil; typedSince = nil
        keysSinceApply = 0
    }

    /// ⌃⌥Z right after a fix: brings back what was typed and remembers the word.
    func undoLast() -> Bool {
        guard let a = applied, keysSinceApply <= 1 else { return false }
        if autoLang != nil, typedSince != nil { bringBack(); return true }
        applied = nil
        Injector.backspaces(a.fix.count + a.boundary.count)
        Injector.type(a.orig + a.boundary)
        if !appliedAbbrev, let lang = LayoutManager.shared.currentLang {
            let w = TextNorm.normalize(a.orig, lang)
            _ = UserStore.shared.touch(.word, lang, w, uses: 1)
        }
        Stats.add(.spellUndone)
        Log.write("spell: undone")
        return true
    }

    /// Hotkey: fix the word just typed (or being typed). `typed` is on screen, followed by `boundary`.
    func fixNow(_ typed: String, lang: Lang, boundary: String) {
        if indexes.isEmpty { warmUp() }
        queue.async {
            let fix = self.correction(typed, lang)
            DispatchQueue.main.async {
                guard let fix = fix else { Notifier.show(L.t("spell.none")); return }
                self.replace(orig: typed, fix: fix, boundary: boundary)
            }
        }
    }

    // MARK: word under the caret (the user came back to it with arrows or backspace)

    private var revisitWork: DispatchWorkItem?
    private var lastRevisit = ""
    /// A word fixed in place: its range in the field, for accepting.
    private var revisit: (element: AXUIElement, range: CFRange, fix: String)?

    /// Called after arrows / backspace; checks the word at the caret after a short pause.
    func caretMoved() {
        guard Settings.shared.spellMode > 0 else { return }
        revisitWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.checkWordAtCaret() }
        revisitWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
    }

    private func checkWordAtCaret() {
        if indexes.isEmpty { warmUp(); return }
        // only words ExoKey isn't tracking right now (the word being typed is checked when it is finished)
        guard !Engine.shared.typingWord, !Predictor.shared.isVisible else { return }
        guard !IsSecureEventInputEnabled(), !FieldGuard.focusedIsSensitive() else { return }
        guard let e = AXFocus.element(timeout: 0.15) else { return }
        var val: CFTypeRef?, rr: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXValueAttribute as CFString, &val) == .success, let text = val as? String,
              AXUIElementCopyAttributeValue(e, kAXSelectedTextRangeAttribute as CFString, &rr) == .success,
              let r = rr, CFGetTypeID(r) == AXValueGetTypeID() else { return }
        var range = CFRange()
        AXValueGetValue(r as! AXValue, .cfRange, &range)
        let ns = text as NSString
        guard range.length == 0, range.location <= ns.length else { return }
        // word around the caret
        func isWordChar(_ i: Int) -> Bool {
            guard i >= 0, i < ns.length, let u = UnicodeScalar(ns.character(at: i)) else { return false }
            return CharacterSet.letters.contains(u) || u == "'" || u == "’" || u == "-"
        }
        var a = range.location, b = range.location
        while isWordChar(a - 1) { a -= 1 }
        while isWordChar(b) { b += 1 }
        guard b - a >= 3 else { return }
        let word = ns.substring(with: NSRange(location: a, length: b - a))
        let key = "\(a):\(word)"
        guard key != lastRevisit else { return }
        lastRevisit = key
        let cyr = word.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) }
        let cur = LayoutManager.shared.currentLang
        let lang: Lang = cyr ? (cur == .uk || cur == .ru ? cur! : .ru) : .en
        queue.async {
            guard let fix = self.correction(word, lang) else { return }
            DispatchQueue.main.async {
                self.generation += 1
                self.offer = (word, fix, "")
                self.typedAfter = nil
                self.revisit = (e, CFRange(location: a, length: b - a), fix)
                let placed = self.showPanel(fix)
                Stats.add(.spellShown)
                Log.write("spell: offered for a revisited word (\(placed))")
            }
        }
    }

    /// Tab on a revisited word: select it in the field and type the fix over it.
    private func acceptRevisit() -> Bool {
        guard let rv = revisit else { return false }
        revisit = nil
        var r = rv.range
        guard let sel = AXValueCreate(.cfRange, &r),
              AXUIElementSetAttributeValue(rv.element, kAXSelectedTextRangeAttribute as CFString, sel) == .success else { return false }
        // make sure exactly the misspelled word is selected (some apps select something else or nothing)
        var st: CFTypeRef?
        guard AXUIElementCopyAttributeValue(rv.element, kAXSelectedTextAttribute as CFString, &st) == .success,
              let selected = st as? String, let o = offer, selected == o.orig else {
            Log.write("spell: revisited word not selected as expected — nothing replaced (selected \((st as? String)?.count ?? -1) chars, expected \(offer?.orig.count ?? -1))")
            return false
        }
        Injector.type(rv.fix)
        Stats.add(.spellAccepted)
        Log.write("spell: accepted (revisited word)")
        return true
    }

    // MARK: plaque

    @discardableResult
    private func showPanel(_ fix: String, more: [String] = []) -> String {
        label.stringValue = "\(fix)  ⇥" + (more.isEmpty ? "" : "     ⇥⇥  " + more.joined(separator: " · "))
        let size = label.fittingSize
        let w = size.width + 16, h = size.height + 8
        let primaryH = NSScreen.screens.first?.frame.height ?? 0
        let origin: NSPoint
        var placed = "caret"
        if let r = CaretLocator.caretRect() {
            origin = NSPoint(x: r.minX - 4, y: primaryH - r.maxY - h - 4)
        } else if let word = offer?.orig, let t = CaretLocator.textRect(containing: word) {
            // no caret position (Chromium browsers without full accessibility): under the line or paragraph
            // that holds the word, not at the bottom of a tall field (a Gmail letter) where nobody looks
            origin = NSPoint(x: t.minX, y: primaryH - t.maxY - h - 4)
            placed = "text"
        } else if let f = CaretLocator.fieldRect() {
            origin = NSPoint(x: f.minX + 8, y: primaryH - f.maxY - h - 4)   // under the input field
            placed = "field"
        } else {
            let m = NSEvent.mouseLocation
            origin = NSPoint(x: m.x + 12, y: m.y - h - 14)
            placed = "mouse"
        }
        panel.setFrame(NSRect(origin: origin, size: NSSize(width: w, height: h)), display: false)
        bg.frame = NSRect(x: 0, y: 0, width: w, height: h)
        label.frame = NSRect(x: 8, y: 4, width: size.width, height: size.height)
        panel.display()
        panel.orderFrontRegardless()
        autoHide?.cancel()
        let hideItem = DispatchWorkItem { [weak self] in self?.dismiss() }
        autoHide = hideItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: hideItem)
        return placed
    }
}
