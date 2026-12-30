import AppKit
import Combine
import NaturalLanguage
import SwiftUI
import Translation

/// Translation of selected text: an icon next to a selection made with the mouse, or the hotkey (⌥D). The window shows
/// the text (it can be edited), the translation and, for the user's own language, the translation back: what the other
/// person will really read. Apple translates on the Mac; Google is a choice in the window and the settings (the text goes out).
/// The local Qwen model was compared on technical texts (2026-12-23): slower and worse than Apple, so it is not offered.
enum TranslateLang {
    /// Shown until the system has told which languages Apple translates; Google knows them all and the extra ones.
    private static let basic = ["ar", "de", "en", "es", "fr", "hi", "id", "it", "ja", "ko", "nl", "pl", "pt", "ru", "th", "tr",
                                "uk", "vi", "zh-Hans", "zh-Hant"]
    private static let googleOnly = ["az", "bg", "ca", "cs", "da", "el", "et", "fa", "fi", "he", "hr", "hu", "hy", "ka", "kk",
                                     "lt", "lv", "no", "ro", "sk", "sl", "sr", "sv"]
    private static var apple: [String] = basic

    static func load() {
        guard #available(macOS 15.0, *) else { return }
        Task {
            let l = Set(await LanguageAvailability().supportedLanguages.map { base($0.minimalIdentifier) })
            await MainActor.run { if l.count > 5 { apple = Array(l) } }
        }
    }

    /// Apple can take over this pair from Google.
    static func appleKnows(_ a: String, _ b: String) -> Bool {
        if #available(macOS 15.0, *) { return apple.contains(a) && apple.contains(b) }
        return false
    }

    static var list: [String] {
        let all = Settings.shared.translateGoogle ? Set(basic + googleOnly) : Set(apple)
        return all.sorted { name($0).localizedCompare(name($1)) == .orderedAscending }
    }

    /// "en-GB" → "en"; Chinese keeps its script.
    static func base(_ id: String) -> String {
        if id.hasPrefix("zh") { return id.contains("Hant") || id.contains("TW") || id.contains("HK") ? "zh-Hant" : "zh-Hans" }
        let b = String(id.prefix { $0 != "-" && $0 != "_" })
        return ["iw": "he", "nb": "no"][b] ?? b
    }

    static func name(_ id: String) -> String {
        let l = Locale(identifier: L.lang.rawValue)
        return (l.localizedString(forIdentifier: id) ?? id).capitalized(with: l)
    }

    /// The first two languages of the Mac: the native one and the one to translate into (English unless it is native).
    static var systemNative: String { base(Locale.preferredLanguages.first { base($0) != "en" } ?? "en") }

    static func detect(_ text: String, native: String, second: String) -> String? {
        let r = NLLanguageRecognizer()
        r.languageHints = [NLLanguage(native): 0.5, NLLanguage(second): 0.3]
        r.processString(String(text.prefix(1000)))
        return r.dominantLanguage.map { base($0.rawValue) }
    }
}

final class TranslateModel: ObservableObject {
    struct Job: Equatable { let id: Int; let text: String; let from: String; let to: String }

    @Published var source = ""
    @Published var from = "auto"             // "auto" or a language
    @Published var to = ""                   // what is translated into now
    @Published var detected: String?
    @Published var result = ""
    @Published var back = ""
    var showBack: Bool { Settings.shared.translateBack }
    @Published var busy = false
    @Published var message = ""
    @Published var pinned = false
    @Published var opened = 0                // counts openings: the cursor goes to the text
    @Published var replacing = false         // the text was selected in an app: the translation can take its place
    /// Work for Apple's sessions, which exist only inside a view
    @Published var forward: Job?
    @Published var backward: Job?

    /// The language to translate into was chosen by hand; otherwise it follows the language of the text.
    @Published private(set) var toPicked = false
    /// Google failed and Apple translated instead: said in the window
    @Published private(set) var note = ""
    private var googleError = ""             // why Google failed: shown when Apple can't help either
    private var gen = 0
    private var bag: Set<AnyCancellable> = []
    private var translated = ""

    init() {
        $source.dropFirst().debounce(for: .seconds(0.6), scheduler: DispatchQueue.main)
            .sink { [weak self] s in if let self, s != self.translated { self.run() } }.store(in: &bag)
    }

    func open(_ text: String) {
        from = "auto"; toPicked = false; detected = nil
        opened += 1
        source = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(5000))
        run()
    }

    func pickFrom(_ l: String) { from = l; run() }
    func pickTo(_ l: String) { toPicked = l != "auto"; if toPicked { to = l }; run() }

    /// Someone else's language → the native one; the native one → the second.
    private func autoTarget(for src: String) -> String {
        let s = Settings.shared
        let t = src == s.translateNative ? s.translateSecond : s.translateNative
        return t != src ? t : src == "en" ? "es" : "en"
    }
    func toggleBack() { Settings.shared.translateBack.toggle(); if showBack, back.isEmpty, !result.isEmpty { runBack() } }

    /// The translation becomes the text.
    func swap() {
        guard let d = from == "auto" ? detected : from, !result.isEmpty else { return }
        let new = to
        if from != "auto" { from = new }
        to = d
        toPicked = d != autoTarget(for: new)
        source = result
        run()
    }

    func run() {
        gen += 1
        let s = Settings.shared, text = source.trimmingCharacters(in: .whitespacesAndNewlines)
        translated = source
        result = ""; back = ""; message = ""; note = ""; googleError = ""; forward = nil; backward = nil
        guard text.contains(where: \.isLetter) else { busy = false; if to.isEmpty { to = s.translateSecond }; return }
        let src = from != "auto" ? from : TranslateLang.detect(text, native: s.translateNative, second: s.translateSecond) ?? "en"
        detected = src
        if !toPicked || to == src { toPicked = false; to = autoTarget(for: src) }
        busy = true
        start(Job(id: gen, text: text, from: src, to: to), back: false)
    }

    private func runBack() {
        guard let d = detected else { return }
        busy = true
        start(Job(id: gen, text: result, from: to, to: d), back: true)
    }

    private func start(_ job: Job, back: Bool) {
        if Settings.shared.translateGoogle {
            // refused a moment ago: more requests would only keep the limit on
            if GoogleTranslate.resting, TranslateLang.appleKnows(job.from, job.to) { return appleInstead(job, back: back) }
            GoogleTranslate.run(job.text, from: job.from, to: job.to) { [weak self] t in
                guard let self, job.id == self.gen else { return }
                if t == nil, TranslateLang.appleKnows(job.from, job.to) { return self.appleInstead(job, back: back) }
                self.finished(job, back: back, t, error: L.t(GoogleTranslate.resting ? "tr.refused" : "tr.netError"))
            }
        } else if #available(macOS 15.0, *) {
            if back { backward = job } else { forward = job }
        } else {
            finished(job, back: back, nil, error: L.t("tr.needs15"))
        }
    }

    private func appleInstead(_ job: Job, back: Bool) {
        googleError = L.t(GoogleTranslate.resting ? "tr.refused" : "tr.netError")
        note = L.t(GoogleTranslate.resting ? "tr.note.refused" : "tr.note.net")
        if back { backward = job } else { forward = job }
    }

    func finished(_ job: Job, back isBack: Bool, _ text: String?, error: String) {
        guard job.id == gen else { return }
        busy = false
        Log.write("translate: \(isBack ? "back " : "")\(job.from) → \(job.to) \(text == nil ? "failed" : "ok") len=\(job.text.count) \(!Settings.shared.translateGoogle ? "apple" : googleError.isEmpty ? "google" : "apple instead of google")")
        guard let text else { message = googleError.isEmpty ? error : googleError; note = ""; return }
        let laid = Self.sameLines(job.text, text)
        if isBack { back = laid } else { result = laid; if showBack { runBack() } }
    }

    /// Blank lines and indents as in the original: Apple puts a blank line between the items of a list.
    /// A translation with another number of written lines stays as it came.
    static func sameLines(_ original: String, _ translation: String) -> String {
        func blank(_ l: Substring) -> Bool { l.allSatisfy(\.isWhitespace) }
        let from = original.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var lines = translation.split(whereSeparator: \.isNewline).filter { !blank($0) }[...]
        guard from.filter({ !blank($0) }).count == lines.count else { return translation }
        return from.map { l in
            blank(l) ? "" : String(l.prefix(while: \.isWhitespace)) + lines.removeFirst().trimmingCharacters(in: .whitespaces)
        }.joined(separator: "\n")
    }
}

/// Google's public web endpoint (no key, unofficial). Used only when chosen in the settings.
enum GoogleTranslate {
    private static func code(_ l: String) -> String { ["zh-Hans": "zh-CN", "zh-Hant": "zh-TW", "he": "iw"][l] ?? l }

    /// Its own session: no cookies, nothing kept on disk. Google answers 429 ("too many requests") from time
    /// to time, to any program on the same Mac (checked 2026-12-24 with a separate one): Apple translates then.
    private static let session = URLSession(configuration: .ephemeral)
    /// After a refusal (429) Google is left alone for five minutes; choosing it again in the window asks at once.
    static var restUntil = Date.distantPast
    static var resting: Bool { Date() < restUntil }

    static func run(_ text: String, from: String, to: String, again: Bool = true, done: @escaping (String?) -> Void) {
        var c = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        c.queryItems = [.init(name: "client", value: "gtx"), .init(name: "sl", value: code(from)),
                        .init(name: "tl", value: code(to)), .init(name: "dt", value: "t")]
        var r = URLRequest(url: c.url!)
        r.httpMethod = "POST"
        r.timeoutInterval = 10
        r.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        r.httpBody = ("q=" + (text.addingPercentEncoding(withAllowedCharacters: safe) ?? "")).data(using: .utf8)
        r.httpShouldHandleCookies = false
        session.dataTask(with: r) { data, answer, error in
            let status = (answer as? HTTPURLResponse)?.statusCode ?? 0
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [Any]
            let t = (j?.first as? [[Any]])?.compactMap { $0.first as? String }.joined()
            if t?.isEmpty == false { DispatchQueue.main.async { done(t) }; return }
            // the reason only, never the text
            let e = error as NSError?
            Log.write("translate: google http=\(status) error=\(e.map { "\($0.domain) \($0.code)" } ?? "none") bytes=\(data?.count ?? 0)\(again && status != 429 ? ", once more" : "")")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if status == 429 { restUntil = Date().addingTimeInterval(300) }
                if again && status != 429 { run(text, from: from, to: to, again: false, done: done) } else { done(nil) }
            }
        }.resume()
    }
}

/// Runs a job in Apple's session; macOS itself asks to download a language when it is missing.
@available(macOS 15.0, *)
private struct AppleTranslation: ViewModifier {
    let job: TranslateModel.Job?
    let done: (TranslateModel.Job, String?, String) -> Void
    @State private var config: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .onChange(of: job, initial: true) { _, j in
                guard let j else { return }
                let new = TranslationSession.Configuration(source: .init(identifier: j.from), target: .init(identifier: j.to))
                if config?.source == new.source, config?.target == new.target { config?.invalidate() } else { config = new }
            }
            .translationTask(config) { session in
                guard let j = job else { return }
                do {
                    let r = try await session.translate(j.text)
                    await MainActor.run { done(j, r.targetText, "") }
                } catch {
                    if Task.isCancelled { return }
                    Log.write("translate: \(error)")
                    await MainActor.run { done(j, nil, L.t("tr.appleError")) }
                }
            }
    }
}

private extension View {
    @ViewBuilder func appleTranslation(_ job: TranslateModel.Job?, _ done: @escaping (TranslateModel.Job, String?, String) -> Void) -> some View {
        if #available(macOS 15.0, *) { modifier(AppleTranslation(job: job, done: done)) } else { self }
    }
}

struct TranslateView: View {
    @ObservedObject var m: TranslateModel
    @ObservedObject private var s = Settings.shared
    @FocusState private var writing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Picker("", selection: Binding(get: { m.from }, set: { m.pickFrom($0) })) {
                    Text(m.from == "auto" && m.detected != nil ? L.t("tr.auto") + ": " + TranslateLang.name(m.detected!) : L.t("tr.auto")).tag("auto")
                    ForEach(TranslateLang.list, id: \.self) { Text(TranslateLang.name($0)).tag($0) }
                }
                .labelsHidden()
                Button { m.swap() } label: { Image(systemName: "arrow.left.arrow.right") }.buttonStyle(.borderless).help(L.t("tr.swap"))
                Picker("", selection: Binding(get: { m.toPicked ? m.to : "auto" }, set: { m.pickTo($0) })) {
                    Text(!m.toPicked && !m.to.isEmpty ? L.t("tr.auto") + ": " + TranslateLang.name(m.to) : L.t("tr.auto")).tag("auto")
                    ForEach(TranslateLang.list, id: \.self) { Text(TranslateLang.name($0)).tag($0) }
                }
                .labelsHidden()
                Spacer(minLength: 0)
                if m.busy { ProgressView().controlSize(.small) }
                Button { Translate.zoom(-1) } label: { Image(systemName: "textformat.size.smaller") }.buttonStyle(.borderless).help(L.t("tr.smaller") + "  ⌘−")
                Button { Translate.zoom(1) } label: { Image(systemName: "textformat.size.larger") }.buttonStyle(.borderless).help(L.t("tr.larger") + "  ⌘+")
                Button { m.pinned.toggle() } label: { Image(systemName: m.pinned ? "pin.fill" : "pin") }.buttonStyle(.borderless).help(L.t("tr.pin"))
                Button { Translate.shared.close() } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
            }
            HStack(alignment: .bottom, spacing: 0) {
                TextEditor(text: $m.source)
                    .font(.system(size: s.translateFont)).scrollContentBackground(.hidden).padding(6)
                    .frame(minHeight: 54)
                    .focused($writing)
                    .overlay(alignment: .topLeading) {
                        if m.source.isEmpty { Text(L.t("tr.write")).font(.system(size: s.translateFont)).foregroundStyle(.secondary).padding(.leading, 11).padding(.top, 6).allowsHitTesting(false) }
                    }
                    .onAppear { writing = true }
                    .onChange(of: m.opened) { _ in writing = true }
                CopyButton(text: m.source).padding(8)
            }
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
            pane(m.message.isEmpty ? m.result : m.message, copy: m.result, dim: !m.message.isEmpty, replace: !m.result.isEmpty)
            if !m.note.isEmpty { Text(m.note).font(.caption).foregroundStyle(.secondary) }
            HStack {
                Button { m.toggleBack() } label: {
                    Label(L.t("tr.back"), systemImage: m.showBack ? "chevron.down" : "chevron.right").font(.caption)
                }
                .buttonStyle(.borderless)
                Spacer()
                // the same text by the other translator at once
                Picker("", selection: Binding(get: { s.translateGoogle }, set: { s.translateGoogle = $0; GoogleTranslate.restUntil = .distantPast; m.run() })) {
                    Text("Apple").tag(false)
                    Text("Google").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
                .help(L.t("tr.engine.apple") + "\n" + L.t("tr.engine.google"))
            }
            if m.showBack { pane(m.back, copy: m.back, dim: false, replace: false) }
        }
        .padding(12)
        .frame(minWidth: 340, maxWidth: .infinity, minHeight: 240, maxHeight: .infinity)
        .overlay(alignment: .bottomTrailing) { ResizeGrip().frame(width: 16, height: 16) }
        .appleTranslation(m.forward) { m.finished($0, back: false, $1, error: $2) }
        .background(Color.clear.appleTranslation(m.backward) { m.finished($0, back: true, $1, error: $2) })
    }

    private func pane(_ t: String, copy: String, dim: Bool, replace: Bool) -> some View {
        HStack(alignment: .top) {
            ScrollView {
                Text(t).font(.system(size: s.translateFont)).textSelection(.enabled).foregroundStyle(dim ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .trailing, spacing: 4) {
                if replace {
                    Button(L.t(m.replacing ? "tr.replace" : "tr.insert") + "  ⌘↩") { Translate.shared.replace() }
                        .controlSize(.small).fixedSize().help(L.t("tr.replace.hint"))
                }
                Spacer(minLength: 0)
                CopyButton(text: copy)
            }
        }
        .padding(8)
        .frame(minHeight: 54)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.accentColor.opacity(0.08)))
    }
}

/// Copies the text of its part of the window; a tick for a second shows that it did.
private struct CopyButton: View {
    let text: String
    @State private var done = 0

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            done += 1
            let n = done
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if done == n { done = 0 } }
        } label: { Image(systemName: done > 0 ? "checkmark" : "doc.on.doc").frame(width: 14, height: 14) }
            .controlSize(.small).disabled(text.isEmpty)
            .help(L.t("tr.copy")).accessibilityLabel(L.t("tr.copy"))
    }
}

/// The corner to drag: the window has no visible frame.
private struct ResizeGrip: NSViewRepresentable {
    final class Grip: NSView {
        private var start = NSRect.zero, from = NSPoint.zero
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { start = window?.frame ?? .zero; from = NSEvent.mouseLocation }
        override func mouseDragged(with event: NSEvent) {
            guard let w = window else { return }
            let p = NSEvent.mouseLocation
            let width = max(w.minSize.width, start.width + p.x - from.x), height = max(w.minSize.height, start.height - (p.y - from.y))
            w.setFrame(NSRect(x: start.minX, y: start.maxY - height, width: width, height: height), display: true)
        }
        override func mouseUp(with event: NSEvent) { Translate.shared.saveSize() }
        override func draw(_ r: NSRect) {
            NSColor.tertiaryLabelColor.setStroke()
            let b = NSBezierPath()
            for d in [4.0, 8.0] { b.move(to: NSPoint(x: bounds.maxX - 4 - d, y: 4)); b.line(to: NSPoint(x: bounds.maxX - 4, y: 4 + d)) }
            b.stroke()
        }
    }
    func makeNSView(context: Context) -> Grip { Grip() }
    func updateNSView(_ v: Grip, context: Context) {}
}

final class Translate {
    static let shared = Translate()

    /// Takes the keyboard without bringing ExoKey to the front; ⌘C / ⌘V… work without a main menu.
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { Translate.shared.close() }
        override func performKeyEquivalent(with e: NSEvent) -> Bool {
            if e.modifierFlags.intersection([.command, .option, .control, .shift]) == .command {
                let actions: [UInt16: Selector] = [8: #selector(NSText.copy(_:)), 9: #selector(NSText.paste(_:)), 7: #selector(NSText.cut(_:)),
                                                   0: #selector(NSText.selectAll(_:)), 6: Selector(("undo:"))]
                if e.keyCode == 36 || e.keyCode == 76 { Translate.shared.replace(); return true }
                if e.keyCode == 24 || e.keyCode == 69 { Translate.zoom(1); return true }
                if e.keyCode == 27 || e.keyCode == 78 { Translate.zoom(-1); return true }
                if e.keyCode == 13 { Translate.shared.close(); return true }      // ⌘W
                if let a = actions[e.keyCode], NSApp.sendAction(a, to: nil, from: self) { return true }
            }
            return super.performKeyEquivalent(with: e)
        }
    }

    private let model = TranslateModel()
    /// Where the text came from: the app and the selection exactly as it was
    private var target: NSRunningApplication?
    private var selected = ""
    private var panel: Panel?
    private var icon: NSPanel?
    private var iconTimer: Timer?
    private var picked = ""
    private var monitor: Any?
    private var downAt = NSPoint.zero
    private var lastPicked: String?

    var isVisible: Bool { panel?.isVisible == true }
    var isKey: Bool { panel?.isKeyWindow == true }

    func start() {
        guard monitor == nil else { return }
        TranslateLang.load()
        // clicks in other apps only: our own windows are not reported here
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown, .scrollWheel]) { [weak self] e in
            self?.mouse(e)
        }
    }

    private func mouse(_ e: NSEvent) {
        switch e.type {
        case .leftMouseUp:
            let at = NSEvent.mouseLocation
            let selecting = e.clickCount >= 2 || hypot(at.x - downAt.x, at.y - downAt.y) > 6
            guard selecting else { lastPicked = nil; return }
            guard Settings.shared.translateOnSelect, !Engine.shared.excludedApp else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.offer(at) }
        case .scrollWheel: hideIcon()
        default:
            downAt = NSEvent.mouseLocation
            hideIcon()
            if isVisible, !model.pinned { close() }
        }
    }

    /// The icon, when the mouse has selected some text (a dragged window or scroll bar leaves the old selection: no icon).
    private func offer(_ at: NSPoint) {
        guard !FieldGuard.focusedIsSensitive(), let t = Selection.axSelected(),
              t.filter(\.isLetter).count >= 2, t != lastPicked else { return }
        lastPicked = t
        picked = t
        let p = icon ?? makeIcon()
        icon = p
        let screen = NSScreen.screens.first { $0.frame.contains(at) }?.visibleFrame ?? .zero
        p.setFrameOrigin(NSPoint(x: min(at.x + 8, screen.maxX - 30), y: max(at.y - 36, screen.minY)))
        p.orderFrontRegardless()
        iconTimer?.invalidate()
        iconTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in self?.hideIcon() }
    }

    private func makeIcon() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 28, height: 28), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.level = .popUpMenu
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.contentView = NSHostingView(rootView: Button { Translate.shared.iconClicked() } label: {
            Image(systemName: "character.bubble").font(.system(size: 14)).frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(.regularMaterial)).contentShape(Rectangle())
        }.buttonStyle(.plain).help(L.t("tr.title")))
        return p
    }

    fileprivate func iconClicked() { hideIcon(); showSelected(picked) }

    /// `ax` stays the mark of the selection for `replace()`, the window gets the text with its line breaks.
    private func showSelected(_ ax: String) {
        Selection.withLineBreaks(ax) { [weak self] t in self?.show(t, selection: ax) }
    }

    func hideIcon() {
        iconTimer?.invalidate()
        icon?.orderOut(nil)
    }

    /// The hotkey: the selected text, or an empty window to write in.
    func hotkey() {
        hideIcon()
        if let ax = Selection.axSelected(), !ax.isEmpty { showSelected(ax); return }
        Selection.readOrCopy { [weak self] t in self?.show(t ?? "") }
    }

    func show(_ text: String, selection: String? = nil, focus: Bool = true) {
        let p = panel ?? makePanel()
        panel = p
        if !(p.isVisible && model.pinned) { place(p) }
        target = NSWorkspace.shared.frontmostApplication
        selected = selection ?? text
        model.replacing = !text.isEmpty
        model.open(text)
        // the keyboard goes to the window; the app stays in front and keeps its selection
        p.orderFrontRegardless()
        if focus { p.makeKey() }
    }

    /// Puts the translation in place of the selected text (or at the caret when nothing was selected).
    func replace() {
        guard !model.result.isEmpty else { return }
        // the spaces and line breaks around the selection stay
        let lead = selected.prefix { $0.isWhitespace }, tail = selected.contains { !$0.isWhitespace } ? String(selected.reversed().prefix { $0.isWhitespace }.reversed()) : ""
        let text = String(lead) + model.result + tail
        let keep = model.pinned
        panel?.orderOut(nil)        // the keyboard goes back to the app
        if let t = target, t != NSWorkspace.shared.frontmostApplication { t.activate(options: []) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in
            defer { if keep { panel?.orderFrontRegardless() } }
            let now = Selection.axSelected()
            // other text is selected by now, or another app is in front: don't overwrite it
            guard target == nil || NSWorkspace.shared.frontmostApplication == target, now == nil || now!.isEmpty || now == selected,
                  !FieldGuard.focusedIsSensitive() else {
                ClipboardHistory.shared.suppress()
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                Notifier.show(L.t("tr.changed"))
                Log.write("translate: selection changed, translation copied instead")
                return
            }
            Selection.paste(text)
            Engine.shared.reset()
            Log.write("translate: inserted len=\(text.count) replacing=\(!selected.isEmpty)")
        }
    }

    /// Bigger or smaller letters in the window (kept).
    static func zoom(_ d: Double) {
        let r = Settings.translateFonts
        Settings.shared.translateFont = min(r.upperBound, max(r.lowerBound, Settings.shared.translateFont + d))
    }

    func saveSize() { if let s = panel?.frame.size { UserDefaults.standard.set([s.width, s.height], forKey: "translateSize") } }

    func close() { saveSize(); model.pinned = false; panel?.orderOut(nil) }

    private func place(_ p: NSPanel) {
        let at = NSEvent.mouseLocation, size = p.frame.size
        let s = NSScreen.screens.first { $0.frame.contains(at) }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        // under the pointer, or above it when there is no room
        let y = at.y - 18 - size.height >= s.minY ? at.y - 18 - size.height : min(at.y + 18, s.maxY - size.height)
        p.setFrameOrigin(NSPoint(x: max(s.minX + 8, min(at.x - 40, s.maxX - size.width - 8)), y: y))
    }

    private func makePanel() -> Panel {
        let p = Panel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 340),
                      styleMask: [.titled, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: true)
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { p.standardWindowButton(b)?.isHidden = true }
        p.isMovableByWindowBackground = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let v = NSHostingView(rootView: TranslateView(m: model).ignoresSafeArea())
        v.sizingOptions = []            // the user sets the size, not the text
        p.contentView = v
        p.minSize = NSSize(width: 340, height: 260)
        let saved = UserDefaults.standard.array(forKey: "translateSize") as? [Double] ?? [420, 340]
        p.setFrame(NSRect(x: 0, y: 0, width: max(340, saved.first ?? 420), height: max(260, saved.last ?? 340)), display: false)
        return p
    }
}
