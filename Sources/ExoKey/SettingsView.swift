import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class HotkeyRecorder: ObservableObject {
    @Published var recording = false
    var monitor: Any?
}

struct HotkeyField: View {
    @Binding var hotkey: Hotkey
    @ObservedObject var rec: HotkeyRecorder
    var allowPlain = false

    var body: some View {
        Button(rec.recording ? L.t("hk.press") : hotkey.display) {
            rec.recording ? stop() : start()
        }
        .frame(minWidth: 140)
        .onDisappear { stop() }
    }

    private func start() {
        rec.recording = true
        Engine.shared.recordingHotkey = true
        rec.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53 && !allowPlain { stop(); return nil } // Esc cancels
            var f = CGEventFlags()
            if e.modifierFlags.contains(.command) { f.insert(.maskCommand) }
            if e.modifierFlags.contains(.option) { f.insert(.maskAlternate) }
            if e.modifierFlags.contains(.control) { f.insert(.maskControl) }
            if e.modifierFlags.contains(.shift) { f.insert(.maskShift) }
            let isF = KeyNames.special[e.keyCode]?.hasPrefix("F") ?? false
            guard allowPlain || f.contains(.maskCommand) || f.contains(.maskAlternate) || f.contains(.maskControl) || isF else { return nil }
            hotkey = Hotkey(keyCode: e.keyCode, mods: f.rawValue)
            stop()
            return nil
        }
    }

    private func stop() {
        rec.recording = false
        Engine.shared.recordingHotkey = false
        if let m = rec.monitor { NSEvent.removeMonitor(m) }
        rec.monitor = nil
    }
}

final class SettingsUIState: ObservableObject {
    @Published var autostart = Settings.shared.autostart
    @Published var confirmDelete = false
    @Published var message = ""
    let recUndo = HotkeyRecorder()
    let recConvert = HotkeyRecorder()
    let recPause = HotkeyRecorder()
    let recSpell = HotkeyRecorder()
    let recCase = HotkeyRecorder()
    let recApp = HotkeyRecorder()
    let recSubtitle = HotkeyRecorder()
    let recTranslate = HotkeyRecorder()
    let recClipboard = HotkeyRecorder()
}

final class AIRecorders {
    let variant = HotkeyRecorder()
    static let shared = AIRecorders()
    let word = HotkeyRecorder(), all = HotkeyRecorder(), hide = HotkeyRecorder(), undo = HotkeyRecorder(), toggle = HotkeyRecorder()
}

struct AISection: View {
    @ObservedObject private var s = Settings.shared
    @ObservedObject private var ai = AIModel.shared
    private let rec = AIRecorders.shared
    @State private var confirmHeavy = false

    private var heavyText: String {
        L.t("ai.heavy", String(format: "%.0f", AIModel.memoryGB(AIModel.current)), String(format: "%.0f", AIModel.macMemoryGB))
    }

    private var stateText: String {
        switch ai.state {
        case .notInstalled: return L.t("ai.state.notInstalled")
        case .downloading(let p): return "\(L.t("ai.state.downloading")) \(Int(p * 100))%"
        case .installed: return L.t("ai.state.installed")
        case .starting: return L.t("ai.state.starting")
        case .ready: return L.t("ai.state.ready")
        case .sleeping: return L.t("ai.state.sleeping")
        case .failed(let e): return L.t("ai.state.failed", e)
        }
    }

    private func applyEnabled(_ on: Bool) {
        s.aiEnabled = on
        if on { AIModel.shared.start() } else { AIModel.shared.stop(); Predictor.shared.hide() }
    }

    var body: some View {
        Section(L.t("ai.title")) {
            Text(L.t("ai.explain")).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(L.t("ai.enable"), isOn: Binding(get: { s.aiEnabled }, set: { applyEnabled($0) }))
            Picker(L.t("ai.mode"), selection: Binding(get: { s.aiMode }, set: { m in
                s.aiMode = m
                if m == .light { AIModel.shared.stop() } else if s.aiEnabled { AIModel.shared.start() }
            })) {
                Text(L.t("ai.mode.model")).tag(AIMode.model)
                Text(L.t("ai.mode.light")).tag(AIMode.light)
            }
            if s.aiMode == .model {
                Picker(L.t("ai.variant"), selection: Binding(get: { s.aiVariant }, set: { v in
                    s.aiVariant = v
                    AIModel.shared.variantChanged()
                })) {
                    Text(L.t("ai.variant.fast")).tag(AIVariant.fast)
                    Text(L.t("ai.variant.quality")).tag(AIVariant.quality)
                }
                HStack {
                    Text(L.t("ai.model", AIModel.modelName)).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    switch ai.state {
                    case .notInstalled, .failed:
                        Button(L.t("ai.download")) {
                            if AIModel.isTooHeavy(AIModel.current) { confirmHeavy = true } else { ai.download() }
                        }
                    case .downloading:
                        Button(L.t("ai.cancel")) { ai.cancel() }
                    default:
                        Button(L.t("ai.remove"), role: .destructive) { ai.remove() }
                    }
                }
                if AIModel.isTooHeavy(AIModel.current) {
                    Text(heavyText).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                if case .downloading(let p) = ai.state { ProgressView(value: p) }
                Text(stateText).font(.caption).foregroundStyle(.secondary)
            }
            Picker(L.t("ai.phrases"), selection: $s.aiPhrases) {
                Text(L.t("ai.phrases.words")).tag(false)
                Text(L.t("ai.phrases.all")).tag(true)
            }
            .pickerStyle(.segmented)
            .alert(L.t("ai.heavy.title"), isPresented: $confirmHeavy) {
                Button(L.t("ai.heavy.go")) { ai.download() }
                Button(L.t("ai.heavy.cancel"), role: .cancel) {}
            } message: { Text(heavyText) }
            if s.aiPhrases {
                Stepper("\(L.t("ai.length")): \(s.aiMaxWords)", value: $s.aiMaxWords, in: 2...15)
            }
            Picker(L.t("ai.confidence"), selection: $s.aiConfidence) {
                Text(L.t("ai.confidence.0")).tag(0)
                Text(L.t("ai.confidence.1")).tag(1)
                Text(L.t("ai.confidence.2")).tag(2)
                Text(L.t("ai.confidence.3")).tag(3)
            }
            .pickerStyle(.segmented)
            Stepper("\(L.t("ai.delay")): \(s.aiDelay)", value: $s.aiDelay, in: 50...1500, step: 10)
            LabeledContent(L.t("ai.langs")) {
                HStack(spacing: 6) {
                    ForEach(Lang.allCases) { l in
                        Toggle(l.short, isOn: Binding(
                            get: { s.aiLangs.contains(l) },
                            set: { on in if on { s.aiLangs.insert(l) } else { s.aiLangs.remove(l) } }))
                            .toggleStyle(.button)
                            .fixedSize()
                    }
                }
            }
            Toggle(L.t("ai.windowContext"), isOn: $s.aiWindowContext)
            Toggle(L.t("ai.learnStyle"), isOn: $s.aiLearnStyle)
            Text(L.t("ai.learnStyle.hint")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(L.t("ai.learnStyle.clear")) { StyleMemory.shared.clear() }
            if AIModel.shared.hasAdapter(.textbook) { Toggle(L.t("ai.textbook"), isOn: $s.aiTextbook) }
            if AIModel.shared.hasAdapter(.mystyle) { Toggle(L.t("ai.mystyle"), isOn: $s.aiMyStyle) }
            Toggle(L.t("ai.personal"), isOn: $s.aiPersonalization)
            Toggle(L.t("ai.learnPhrases"), isOn: $s.learnPhrases).disabled(!s.aiPersonalization)
            Button(L.t("ai.clear")) { UserStore.shared.clearPersonalization() }
        }
    }
}

private extension View {
    /// A note under a section: all of its lines, from the left edge.
    func footer() -> some View { fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading) }
}

/// Counters of what ExoKey has done (on this Mac only).
private struct StatsSection: View {
    @State private var version = 0

    private var rows: [(String, String)] {
        _ = version
        let shown = Stats.get(.aiShown), acc = Stats.get(.aiAccepted), ss = Stats.get(.spellShown), sa = Stats.get(.spellAccepted)
        let lf = Stats.get(.layoutFixed), lu = Stats.get(.layoutUndone)
        return [
            (L.t("stats.layout", "\(lf)"), L.t("stats.undone", "\(lu) (\(Stats.pct(lu, lf)))")),
            (L.t("stats.spell", "\(ss)"), L.t("stats.accepted", "\(sa) (\(Stats.pct(sa, max(ss, sa))))") + ", " + L.t("stats.undone", "\(Stats.get(.spellUndone))")),
            (L.t("stats.ai", "\(shown)"), L.t("stats.accepted", "\(acc) (\(Stats.pct(acc, shown)))") + ", " + L.t("stats.aiHit", "\(Stats.get(.aiHitWords))")),
            (L.t("stats.contacts", "\(Stats.get(.contactInserted))"), ""),
        ]
    }

    var body: some View {
        Section {
            ForEach(rows, id: \.0) { r in LabeledContent(r.0) { Text(r.1) } }
            Button(L.t("stats.reset")) { Stats.reset(); version += 1 }
        } header: {
            Text(L.t("stats.title"))
        } footer: {
            if let d = Stats.since { Text(L.t("stats.since", d.formatted(date: .long, time: .omitted))).font(.caption).foregroundStyle(.secondary).footer() }
        }
    }
}

private struct AboutSection: View {
    var body: some View {
        Section {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading) {
                    Text("ExoKey").font(.title2.bold())
                    Text("\(Updater.currentVersion) (build \(Updater.currentBuild))").foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            LabeledContent(L.t("set.site")) { Link("exokey.top", destination: AppDelegate.siteURL) }
            LabeledContent("GitHub") { Link("jandiradmin/ExoKey", destination: URL(string: "https://github.com/jandiradmin/ExoKey")!) }
            if let u = AppDelegate.donateURL {
                LabeledContent(L.t("menu.donate")) { Link("Buy Me a Coffee", destination: u) }
            }
        } footer: {
            Text("Dictionaries: FrequencyWords (CC BY-SA 4.0), LibreOffice hunspell dictionaries.").font(.caption).foregroundStyle(.secondary).footer()
        }
    }
}

/// The pages of the settings, in the order of the list on the left.
enum SettingsPage: String, CaseIterable, Identifiable {
    case general, layout, text, shortcuts, dictionary, ai, translate, hotkeys, exceptions, stats, about
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .layout: return "keyboard"
        case .text: return "textformat"
        case .shortcuts: return "text.insert"
        case .dictionary: return "character.book.closed"
        case .ai: return "sparkles"
        case .translate: return "character.bubble"
        case .hotkeys: return "command"
        case .exceptions: return "nosign"
        case .stats: return "chart.bar"
        case .about: return "info.circle"
        }
    }
}

struct SettingsView: View {
    @ObservedObject private var s = Settings.shared
    @StateObject private var ui = SettingsUIState()
    @AppStorage("settingsPage") private var page = SettingsPage.general
    private let ai = AIRecorders.shared

    var body: some View {
        HStack(spacing: 0) {
            List(selection: Binding(get: { page }, set: { if let p = $0 { page = p } })) {
                ForEach(SettingsPage.allCases) { p in Label(L.t("set.page." + p.rawValue), systemImage: p.icon).tag(p) }
            }
            .listStyle(.sidebar)
            .frame(width: 200)
            Divider()
            if page == .dictionary {
                DictionaryView()
            } else {
                Form { content }
                    .formStyle(.grouped)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(page)               // each page starts at its top
            }
        }
        .frame(minWidth: 860, minHeight: 480)
        .confirmationDialog(L.t("set.deleteAll.confirm"), isPresented: $ui.confirmDelete) {
            Button(L.t("dict.delete"), role: .destructive) { UserStore.shared.deleteAll(); StyleMemory.shared.clear(); ClipboardHistory.shared.clear(); ui.message = "✓" }
        }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .general: generalPage
        case .layout: layoutPage
        case .text: textPage
        case .shortcuts: shortcutsPage
        case .dictionary: EmptyView()       // a table, not a form: see body
        case .ai: aiPage
        case .translate: translatePage
        case .hotkeys: hotkeysPage
        case .exceptions: exceptionsPage
        case .stats: statsPage
        case .about: aboutPage
        }
    }

    @ViewBuilder private var generalPage: some View {
        Section(L.t("set.general")) {
            Toggle(L.t("menu.enabled"), isOn: $s.enabled)
            Toggle(L.t("set.autostart"), isOn: $ui.autostart)
                .onChange(of: ui.autostart) { s.autostart = $0 }
            Picker(L.t("set.uiLang"), selection: $s.uiLang) {
                Text(L.t("set.uiLang.system")).tag(UILang.system)
                Text("Русский").tag(UILang.ru)
                Text("Українська").tag(UILang.uk)
                Text("English").tag(UILang.en)
            }
            Toggle(L.t("set.notifications"), isOn: $s.notifications)
            Picker(L.t("set.badge"), selection: $s.badgeMode) {
                Text(L.t("set.badge.0")).tag(0)
                Text(L.t("set.badge.1")).tag(1)
                Text(L.t("set.badge.2")).tag(2)
            }
            .pickerStyle(.segmented)
        }
    }

    @ViewBuilder private var layoutPage: some View {
        Section(L.t("set.languages")) {
            ForEach(Lang.allCases) { l in
                Toggle(L.langName(l), isOn: Binding(
                    get: { s.activeLangs.contains(l) },
                    set: { on in if on { s.activeLangs.insert(l) } else { s.activeLangs.remove(l) } }))
            }
            Picker(L.t("set.minLetters"), selection: $s.minLetters) {
                Text("2").tag(2)
                Text("3").tag(3)
            }
            .pickerStyle(.segmented)
        }
        Section {
            Toggle(L.t("set.skipAllCaps"), isOn: $s.skipAllCaps)
            Toggle(L.t("set.implicitUndo"), isOn: $s.implicitUndo)
        }
        Section {
            Toggle(L.t("set.rememberAppLayout"), isOn: $s.rememberAppLayout)
            ForEach(s.appLayouts.keys.sorted(), id: \.self) { id in
                HStack {
                    Text(appName(id))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { s.appLayouts[id] ?? "en" },
                        set: { s.appLayouts[id] = $0 })) {
                        ForEach(installedLangs) { l in Text(L.langName(l)).tag(l.rawValue) }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                    Toggle(L.t("set.appLayouts.lock"), isOn: Binding(
                        get: { s.appLayoutLocks.contains(id) },
                        set: { on in if on { if !s.appLayoutLocks.contains(id) { s.appLayoutLocks.append(id) } } else { s.appLayoutLocks.removeAll { $0 == id } } }))
                        .toggleStyle(.checkbox)
                        .fixedSize()
                    Button(L.t("set.remove")) { s.appLayouts[id] = nil; s.appLayoutLocks.removeAll { $0 == id } }
                }
            }
            Button(L.t("set.add")) { addAppLayout() }
        } header: {
            Text(L.t("set.appLayouts"))
        } footer: {
            Text(L.t("set.appLayouts.hint")).font(.caption).foregroundStyle(.secondary).footer()
        }
        Section(L.t("set.learning")) {
            Toggle(L.t("set.learning"), isOn: $s.learning)
            Picker(L.t("set.addMode"), selection: $s.addMode) {
                Text(L.t("set.addMode.confirm")).tag(AddMode.confirm)
                Text(L.t("set.addMode.repeated")).tag(AddMode.repeated)
                Text(L.t("set.addMode.immediate")).tag(AddMode.immediate)
            }
            Stepper("\(L.t("set.repeatCount")): \(s.repeatCount)", value: $s.repeatCount, in: 2...10)
                .disabled(s.addMode != .repeated)
            Stepper("\(L.t("set.undos")): \(s.undosToException)", value: $s.undosToException, in: 1...10)
        }
    }

    @ViewBuilder private var textPage: some View {
        Section(L.t("set.page.text")) {
            Picker(L.t("set.spell"), selection: Binding(get: { s.spellMode }, set: { s.spellMode = $0; SpellFix.shared.warmUp() })) {
                Text(L.t("set.spell.0")).tag(0)
                Text(L.t("set.spell.1")).tag(1)
                Text(L.t("set.spell.2")).tag(2)
            }
            .pickerStyle(.segmented)
            if s.spellMode == 2 { Text(L.t("set.spell.hint")).font(.caption).foregroundStyle(.secondary) }
            Toggle(L.t("set.doubleSpace"), isOn: $s.doubleSpacePeriod)
            Toggle(L.t("set.fixNameCase"), isOn: $s.fixNameCase)
            Toggle(L.t("set.calculator"), isOn: $s.calculator)
        }
        Section(L.t("set.contactsTitle")) {
            Toggle(L.t("set.contacts"), isOn: Binding(get: { s.contactsEnabled },
                                                      set: { s.contactsEnabled = $0; if $0 { ContactPicker.shared.ensureLoaded() } }))
        }
        Section(L.t("set.clipboardTitle")) {
            Toggle(L.t("set.clipboard"), isOn: $s.clipboardHistory)
            Toggle(L.t("set.clipboardAssist"), isOn: $s.clipboardAssist).disabled(!s.clipboardHistory)
            Button(L.t("set.clipboardClear")) { ClipboardHistory.shared.clear() }
        }
    }

    @ViewBuilder private var shortcutsPage: some View {
        Section {
            SnippetsEditor()
        } header: {
            Text(L.t("snip.title"))
        } footer: {
            Text(L.t("snip.hint")).font(.caption).foregroundStyle(.secondary).footer()
        }
        Section {
            TextEditor(text: $s.abbreviations)
                .font(.system(size: 13, design: .monospaced))
                .frame(height: 150)
        } header: {
            Text(L.t("set.abbrevTab"))
        } footer: {
            Text(L.t("set.abbrevHint")).font(.caption).foregroundStyle(.secondary).footer()
        }
    }

    @ViewBuilder private var aiPage: some View {
        AISection()
    }

    @ViewBuilder private var translatePage: some View {
        Section {
            Toggle(L.t("tr.onSelect"), isOn: $s.translateOnSelect)
            Picker(L.t("tr.engine"), selection: $s.translateGoogle) {
                Text(L.t("tr.engine.apple")).tag(false)
                Text(L.t("tr.engine.google")).tag(true)
            }
            Picker(L.t("tr.native"), selection: $s.translateNative) {
                ForEach(TranslateLang.list, id: \.self) { Text(TranslateLang.name($0)).tag($0) }
            }
            Picker(L.t("tr.second"), selection: $s.translateSecond) {
                ForEach(TranslateLang.list, id: \.self) { Text(TranslateLang.name($0)).tag($0) }
            }
        } header: {
            Text(L.t("tr.title"))
        } footer: {
            Text(L.t(s.translateGoogle ? "tr.hint.google" : "tr.hint.apple")).font(.caption).foregroundStyle(.secondary).footer()
        }
        Section(L.t("tr.window")) {
            Toggle(L.t("tr.backAlways"), isOn: $s.translateBack)
            Stepper("\(L.t("tr.font")): \(Int(s.translateFont))", value: $s.translateFont, in: Settings.translateFonts)
        }
        Section(L.t("tr.whileTyping")) {
            Toggle(L.t("set.subtitle"), isOn: $s.subtitle)
        }
    }

    @ViewBuilder private var hotkeysPage: some View {
        Section(L.t("set.hotkeys")) {
            LabeledContent(L.t("hk.undo")) { HotkeyField(hotkey: $s.hkUndo, rec: ui.recUndo) }
            LabeledContent(L.t("hk.convert")) { HotkeyField(hotkey: $s.hkConvert, rec: ui.recConvert) }
            LabeledContent(L.t("hk.pause")) { HotkeyField(hotkey: $s.hkPause, rec: ui.recPause) }
            LabeledContent(L.t("hk.app")) { HotkeyField(hotkey: $s.hkApp, rec: ui.recApp) }
            LabeledContent(L.t("hk.spell")) { HotkeyField(hotkey: $s.hkSpell, rec: ui.recSpell) }
            LabeledContent(L.t("hk.case")) { HotkeyField(hotkey: $s.hkCase, rec: ui.recCase) }
            LabeledContent(L.t("hk.clipboard")) { HotkeyField(hotkey: $s.hkClipboard, rec: ui.recClipboard) }
        }
        Section(L.t("ai.title")) {
            LabeledContent(L.t("hk.acceptWord")) { HotkeyField(hotkey: $s.hkAcceptWord, rec: ai.word, allowPlain: true) }
            LabeledContent(L.t("hk.acceptAll")) { HotkeyField(hotkey: $s.hkAcceptAll, rec: ai.all, allowPlain: true) }
            LabeledContent(L.t("hk.nextVariant")) { HotkeyField(hotkey: $s.hkNextVariant, rec: ai.variant, allowPlain: true) }
            LabeledContent(L.t("hk.hide")) { HotkeyField(hotkey: $s.hkHide, rec: ai.hide, allowPlain: true) }
            LabeledContent(L.t("hk.undoInsert")) { HotkeyField(hotkey: $s.hkUndoInsert, rec: ai.undo) }
            LabeledContent(L.t("hk.toggleAI")) { HotkeyField(hotkey: $s.hkToggleAI, rec: ai.toggle) }
        }
        Section(L.t("set.page.translate")) {
            LabeledContent(L.t("tr.hotkey")) { HotkeyField(hotkey: $s.hkTranslate, rec: ui.recTranslate) }
            LabeledContent(L.t("hk.subtitle")) { HotkeyField(hotkey: $s.hkSubtitle, rec: ui.recSubtitle) }
        }
    }

    @ViewBuilder private var exceptionsPage: some View {
        Section(L.t("set.excluded")) {
            ForEach(s.excludedApps, id: \.self) { id in
                HStack {
                    Text(appName(id))
                    Text(id).foregroundStyle(.secondary).font(.caption)
                    Spacer()
                    Button(L.t("set.remove")) { s.excludedApps.removeAll { $0 == id } }
                }
            }
            Button(L.t("set.add")) { addApp() }
        }
        Section {
            ForEach(s.excludedSites, id: \.self) { site in
                HStack {
                    Text(site)
                    Spacer()
                    Button(L.t("set.remove")) { s.excludedSites.removeAll { $0 == site } }
                }
            }
            if s.excludedSites.isEmpty { Text(L.t("set.sites.none")).foregroundStyle(.secondary) }
        } header: {
            Text(L.t("set.sites"))
        } footer: {
            Text(L.t("set.sites.hint")).font(.caption).foregroundStyle(.secondary).footer()
        }
        Section(L.t("ai.excluded")) {
            ForEach(s.aiExcludedApps, id: \.self) { id in
                HStack {
                    Text(id.hasSuffix("*") ? id : SettingsView.appName(id))
                    Text(id).foregroundStyle(.secondary).font(.caption)
                    Spacer()
                    Button(L.t("set.remove")) { s.aiExcludedApps.removeAll { $0 == id } }
                }
            }
            Button(L.t("set.add")) {
                for id in SettingsView.pickApps() where !s.aiExcludedApps.contains(id) { s.aiExcludedApps.append(id) }
            }
        }
    }

    @ViewBuilder private var statsPage: some View {
        StatsSection()
        Section(L.t("set.data")) {
            HStack {
                Button(L.t("set.export")) { exportJSON() }
                Button(L.t("set.import")) { importJSON() }
                Button(L.t("set.backup")) { backup() }
                Button(L.t("set.restore")) { restore() }
            }
            HStack {
                Button(L.t("set.resetLearning")) { UserStore.shared.resetLearning(); ui.message = "✓" }
                Button(L.t("set.deleteAll"), role: .destructive) { ui.confirmDelete = true }
            }
            if !ui.message.isEmpty { Text(ui.message).foregroundStyle(.secondary) }
            Text(L.t("set.copies")).foregroundStyle(.secondary).font(.caption)
        }
    }

    @ViewBuilder private var aboutPage: some View {
        AboutSection()
        Section(L.t("set.updates")) {
            Toggle(L.t("set.checkUpdates"), isOn: $s.checkUpdates)
            Button(L.t("menu.checkUpdates")) { Updater.shared.check(manual: true) }
        }
    }

    private var installedLangs: [Lang] { Lang.allCases.filter { LayoutManager.shared.layouts[$0] != nil } }

    static func pickApps() -> [String] {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return [] }
        return p.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
    }

    static func appName(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path)
    }

    private func appName(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path)
    }

    private func addApp() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return }
        for u in p.urls {
            if let id = Bundle(url: u)?.bundleIdentifier, !s.excludedApps.contains(id) { s.excludedApps.append(id) }
        }
    }

    private func addAppLayout() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return }
        let def = LayoutManager.shared.currentLang?.rawValue ?? "en"
        for u in p.urls {
            if let id = Bundle(url: u)?.bundleIdentifier, s.appLayouts[id] == nil { s.appLayouts[id] = def }
        }
    }

    private func exportJSON() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "exokey-dictionary.json"
        p.allowedContentTypes = [.json]
        guard p.runModal() == .OK, let u = p.url else { return }
        do { try UserStore.shared.exportJSON(to: u); ui.message = "✓ \(u.lastPathComponent)" } catch { ui.message = error.localizedDescription }
    }

    private func importJSON() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        guard p.runModal() == .OK, let u = p.url else { return }
        do { let n = try UserStore.shared.importJSON(from: u); ui.message = "✓ \(n)" } catch { ui.message = error.localizedDescription }
    }

    private func backup() {
        let p = NSSavePanel()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        p.nameFieldStringValue = "exokey-backup-\(f.string(from: Date())).sqlite"
        guard p.runModal() == .OK, let u = p.url else { return }
        do { try UserStore.shared.backup(to: u); ui.message = "✓ \(u.lastPathComponent)" } catch { ui.message = error.localizedDescription }
    }

    private func restore() {
        let p = NSOpenPanel()
        guard p.runModal() == .OK, let u = p.url else { return }
        do { try UserStore.shared.restore(from: u); ui.message = "✓" } catch { ui.message = error.localizedDescription }
    }
}
