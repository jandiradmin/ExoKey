import AppKit
import Combine
import ServiceManagement

struct Hotkey: Codable, Equatable {
    var keyCode: UInt16
    var mods: UInt64   // CGEventFlags raw value subset: cmd/opt/ctrl/shift

    static let relevant: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]

    func matches(code: UInt16, flags: CGEventFlags) -> Bool {
        code == keyCode && flags.intersection(Self.relevant).rawValue == mods
    }

    var display: String {
        let f = CGEventFlags(rawValue: mods)
        var s = ""
        if f.contains(.maskControl) { s += "⌃" }
        if f.contains(.maskAlternate) { s += "⌥" }
        if f.contains(.maskShift) { s += "⇧" }
        if f.contains(.maskCommand) { s += "⌘" }
        return s + KeyNames.name(keyCode)
    }
}

enum KeyNames {
    static let special: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc", 117: "⌦",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "PgUp", 121: "PgDn",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
    ]
    static func name(_ code: UInt16) -> String {
        if let s = special[code] { return s }
        if let en = LayoutManager.shared.layouts[.en], let c = en.char(KeyStroke(code: code, shift: false, caps: false)) {
            return c.uppercased()
        }
        return "#\(code)"
    }
}

enum AddMode: String, CaseIterable, Codable, Identifiable {
    case confirm, repeated, immediate
    var id: String { rawValue }
}

enum AIMode: String, CaseIterable, Codable, Identifiable {
    case model, light
    var id: String { rawValue }
}

enum AIVariant: String, CaseIterable, Codable, Identifiable {
    case fast, quality
    var id: String { rawValue }
}

enum UILang: String, CaseIterable, Codable, Identifiable {
    case system, ru, uk, en
    var id: String { rawValue }
}

final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var enabled: Bool { didSet { d.set(enabled, forKey: "enabled") } }
    @Published var activeLangs: Set<Lang> { didSet { d.set(activeLangs.map(\.rawValue), forKey: "activeLangs") } }
    @Published var minLetters: Int { didSet { d.set(minLetters, forKey: "minLetters") } }
    @Published var learning: Bool { didSet { d.set(learning, forKey: "learning") } }
    @Published var addMode: AddMode { didSet { d.set(addMode.rawValue, forKey: "addMode") } }
    @Published var repeatCount: Int { didSet { d.set(repeatCount, forKey: "repeatCount") } }
    @Published var undosToException: Int { didSet { d.set(undosToException, forKey: "undosToException") } }
    @Published var notifications: Bool { didSet { d.set(notifications, forKey: "notifications") } }
    @Published var uiLang: UILang { didSet { d.set(uiLang.rawValue, forKey: "uiLang") } }
    @Published var excludedApps: [String] { didSet { d.set(excludedApps, forKey: "excludedApps") } }
    /// Web sites where ExoKey is off ("docs.google.com/spreadsheets"): ⌃⌥E in a browser
    @Published var excludedSites: [String] { didSet { d.set(excludedSites, forKey: "excludedSites") } }
    @Published var aiEnabled: Bool { didSet { d.set(aiEnabled, forKey: "aiEnabled") } }
    @Published var aiMode: AIMode { didSet { d.set(aiMode.rawValue, forKey: "aiMode") } }
    @Published var aiVariant: AIVariant { didSet { d.set(aiVariant.rawValue, forKey: "aiVariant") } }
    /// 0 = careful (short, sure), 1 = normal, 2 = bold (longer, more guesses)
    @Published var aiConfidence: Int { didSet { d.set(aiConfidence, forKey: "aiConfidence") } }
    @Published var aiLearnStyle: Bool { didSet { d.set(aiLearnStyle, forKey: "aiLearnStyle") } }
    /// 0 off, 1 on layout change, 2 always while typing
    /// 0 off, 1 suggest (Tab), 2 replace automatically
    @Published var spellMode: Int { didSet { d.set(spellMode, forKey: "spellMode") } }
    /// Shortcuts, one a line: "те = т.е. | то есть" (Abbreviations)
    @Published var abbreviations: String { didSet { d.set(abbreviations, forKey: "abbreviations"); abbrevTable = Abbreviations.parse(abbreviations) } }
    /// Ready texts called by ";name"
    @Published var snippets: [Snippet] { didSet { d.set(try? JSONEncoder().encode(snippets), forKey: "snippets") } }
    private(set) var abbrevTable: [String: [Abbreviations.Entry]] = [:]
    @Published var hkSpell: Hotkey { didSet { save(hkSpell, "hkSpell") } }
    @Published var badgeMode: Int { didSet { d.set(badgeMode, forKey: "badgeMode") } }
    @Published var fixNameCase: Bool { didSet { d.set(fixNameCase, forKey: "fixNameCase") } }
    @Published var aiWindowContext: Bool { didSet { d.set(aiWindowContext, forKey: "aiWindowContext") } }
    @Published var aiPhrases: Bool { didSet { d.set(aiPhrases, forKey: "aiPhrases") } }
    @Published var aiMaxWords: Int { didSet { d.set(aiMaxWords, forKey: "aiMaxWords") } }
    @Published var aiDelay: Int { didSet { d.set(aiDelay, forKey: "aiDelay") } }
    @Published var aiLangs: Set<Lang> { didSet { d.set(aiLangs.map(\.rawValue), forKey: "aiLangs") } }
    @Published var aiExcludedApps: [String] { didSet { d.set(aiExcludedApps, forKey: "aiExcludedApps") } }
    @Published var aiPersonalization: Bool { didSet { d.set(aiPersonalization, forKey: "aiPersonalization") } }
    @Published var learnPhrases: Bool { didSet { d.set(learnPhrases, forKey: "learnPhrases") } }
    /// Two spaces after a word → ". " ("? " for a question, "! " for a greeting)
    @Published var doubleSpacePeriod: Bool { didSet { d.set(doubleSpacePeriod, forKey: "doubleSpacePeriod") } }
    /// The translation line under the text after a pause (ru/uk → en, en → corrected en + meaning)
    @Published var subtitle: Bool { didSet { d.set(subtitle, forKey: "subtitle"); if !subtitle { Subtitle.shared.hide() } } }
    @Published var hkSubtitle: Hotkey { didSet { save(hkSubtitle, "hkSubtitle") } }
    /// Translation of selected text: an icon after selecting with the mouse, a hotkey, the two languages, who translates
    @Published var translateOnSelect: Bool { didSet { d.set(translateOnSelect, forKey: "translateOnSelect"); if !translateOnSelect { Translate.shared.hideIcon() } } }
    @Published var translateNative: String { didSet { d.set(translateNative, forKey: "translateNative") } }
    @Published var translateSecond: String { didSet { d.set(translateSecond, forKey: "translateSecond") } }
    @Published var translateGoogle: Bool { didSet { d.set(translateGoogle, forKey: "translateGoogle") } }
    /// The translation window: the text translated back is shown, the size of the letters
    @Published var translateBack: Bool { didSet { d.set(translateBack, forKey: "translateBack") } }
    @Published var translateFont: Double { didSet { d.set(translateFont, forKey: "translateFont") } }
    static let translateFonts = 11.0...28.0
    @Published var hkTranslate: Hotkey { didSet { save(hkTranslate, "hkTranslate") } }
    @Published var hkAcceptWord: Hotkey { didSet { save(hkAcceptWord, "hkAcceptWord") } }
    @Published var hkAcceptAll: Hotkey { didSet { save(hkAcceptAll, "hkAcceptAll") } }
    /// Another variant instead of the suggestion on screen
    @Published var hkNextVariant: Hotkey { didSet { save(hkNextVariant, "hkNextVariant") } }
    @Published var hkHide: Hotkey { didSet { save(hkHide, "hkHide") } }
    @Published var hkUndoInsert: Hotkey { didSet { save(hkUndoInsert, "hkUndoInsert") } }
    @Published var hkToggleAI: Hotkey { didSet { save(hkToggleAI, "hkToggleAI") } }
    @Published var skipAllCaps: Bool { didSet { d.set(skipAllCaps, forKey: "skipAllCaps") } }
    var firstRunDone: Bool {
        get { d.bool(forKey: "firstRunDone") }
        set { d.set(newValue, forKey: "firstRunDone") }
    }
    @Published var calculator: Bool { didSet { d.set(calculator, forKey: "calculator") } }
    @Published var contactsEnabled: Bool { didSet { d.set(contactsEnabled, forKey: "contactsEnabled") } }
    @Published var aiTextbook: Bool { didSet { d.set(aiTextbook, forKey: "aiTextbook") } }
    @Published var aiMyStyle: Bool { didSet { d.set(aiMyStyle, forKey: "aiMyStyle") } }
    @Published var checkUpdates: Bool { didSet { d.set(checkUpdates, forKey: "checkUpdates"); if checkUpdates { Updater.shared.start() } } }
    @Published var learnNames: Bool { didSet { d.set(learnNames, forKey: "learnNames") } }
    @Published var implicitUndo: Bool { didSet { d.set(implicitUndo, forKey: "implicitUndo") } }
    /// bundle id -> layout language to switch to when the app becomes active
    @Published var appLayouts: [String: String] { didSet { d.set(appLayouts, forKey: "appLayouts") } }
    /// Apps where auto-correction may switch only to the assigned language
    @Published var appLayoutLocks: [String] { didSet { d.set(appLayoutLocks, forKey: "appLayoutLocks") } }
    /// Returning to an app brings back the layout it was left with (apps with an assigned layout use that one)
    @Published var rememberAppLayout: Bool { didSet { d.set(rememberAppLayout, forKey: "rememberAppLayout") } }
    var hotkeys: [Hotkey] {
        [hkSpell, hkSubtitle, hkTranslate, hkAcceptWord, hkAcceptAll, hkNextVariant, hkHide, hkUndoInsert, hkToggleAI,
         hkUndo, hkConvert, hkPause, hkCase, hkApp, hkClipboard]
    }
    @Published var hkUndo: Hotkey { didSet { save(hkUndo, "hkUndo") } }
    @Published var hkConvert: Hotkey { didSet { save(hkConvert, "hkConvert") } }
    @Published var hkPause: Hotkey { didSet { save(hkPause, "hkPause") } }
    @Published var hkCase: Hotkey { didSet { save(hkCase, "hkCase") } }
    /// Turns ExoKey on / off in the frontmost app (adds it to / removes it from "Don't work in apps")
    @Published var hkApp: Hotkey { didSet { save(hkApp, "hkApp") } }
    @Published var hkClipboard: Hotkey { didSet { save(hkClipboard, "hkClipboard") } }
    /// Keep a history of copied text (this Mac only, 7 days, secrets skipped)
    @Published var clipboardHistory: Bool { didSet { d.set(clipboardHistory, forKey: "clipboardHistory") } }
    /// Use the history while typing: its words are not typos, completions, AI context
    @Published var clipboardAssist: Bool { didSet { d.set(clipboardAssist, forKey: "clipboardAssist") } }

    private init() {
        d.register(defaults: [
            "enabled": true, "minLetters": 3, "learning": true, "addMode": AddMode.repeated.rawValue,
            "repeatCount": 3, "undosToException": 2, "notifications": true, "uiLang": UILang.system.rawValue,
            "excludedApps": ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.keychainaccess"],
            "activeLangs": ["en", "ru", "uk"],
            "aiEnabled": false, "aiMode": AIMode.model.rawValue, "aiPhrases": true, "badgeMode": 1, "spellMode": 1, "abbreviations": Abbreviations.defaultText, "fixNameCase": false, "aiLearnStyle": false, "aiVariant": AIVariant.fast.rawValue, "aiWindowContext": true, "aiMaxWords": 10, "aiDelay": 80, "aiConfidence": 1,
            "aiLangs": ["en", "ru", "uk"], "aiPersonalization": true, "learnPhrases": false,
            "aiExcludedApps": ["com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.VSCode",
                               "com.todesktop.230313mzl4w4u92", "com.apple.dt.Xcode", "dev.zed.Zed", "dev.warp.Warp-Stable",
                               "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty", "com.sublimetext.4",
                               "com.jetbrains.*", "com.apple.keychainaccess"], "skipAllCaps": true,
            "calculator": true, "contactsEnabled": true, "checkUpdates": true, "aiTextbook": false, "aiMyStyle": false, "learnNames": true, "implicitUndo": true,
            "clipboardHistory": true, "clipboardAssist": true,
        ])
        enabled = d.bool(forKey: "enabled")
        activeLangs = Set((d.stringArray(forKey: "activeLangs") ?? []).compactMap(Lang.init(rawValue:)))
        minLetters = d.integer(forKey: "minLetters")
        learning = d.bool(forKey: "learning")
        addMode = AddMode(rawValue: d.string(forKey: "addMode") ?? "") ?? .repeated
        repeatCount = d.integer(forKey: "repeatCount")
        undosToException = d.integer(forKey: "undosToException")
        notifications = d.bool(forKey: "notifications")
        uiLang = UILang(rawValue: d.string(forKey: "uiLang") ?? "") ?? .system
        excludedApps = d.stringArray(forKey: "excludedApps") ?? []
        excludedSites = d.stringArray(forKey: "excludedSites") ?? []
        aiEnabled = d.bool(forKey: "aiEnabled")
        skipAllCaps = d.bool(forKey: "skipAllCaps")
        aiMode = AIMode(rawValue: d.string(forKey: "aiMode") ?? "") ?? .model
        aiPhrases = d.bool(forKey: "aiPhrases")
        aiWindowContext = d.bool(forKey: "aiWindowContext")
        badgeMode = d.integer(forKey: "badgeMode")
        spellMode = d.integer(forKey: "spellMode")
        let abbr = d.string(forKey: "abbreviations") ?? ""
        abbreviations = abbr
        abbrevTable = Abbreviations.parse(abbr)
        snippets = d.data(forKey: "snippets").flatMap { try? JSONDecoder().decode([Snippet].self, from: $0) } ?? Snippet.examples
        fixNameCase = d.bool(forKey: "fixNameCase")
        aiLearnStyle = d.bool(forKey: "aiLearnStyle")
        aiConfidence = d.integer(forKey: "aiConfidence")
        aiVariant = AIVariant(rawValue: d.string(forKey: "aiVariant") ?? "") ?? .fast
        aiMaxWords = d.integer(forKey: "aiMaxWords")
        aiDelay = d.integer(forKey: "aiDelay")
        aiLangs = Set((d.stringArray(forKey: "aiLangs") ?? []).compactMap(Lang.init(rawValue:)))
        aiExcludedApps = d.stringArray(forKey: "aiExcludedApps") ?? []
        aiPersonalization = d.bool(forKey: "aiPersonalization")
        learnPhrases = d.bool(forKey: "learnPhrases")
        doubleSpacePeriod = d.object(forKey: "doubleSpacePeriod") as? Bool ?? true
        subtitle = d.object(forKey: "subtitle") as? Bool ?? true
        calculator = d.bool(forKey: "calculator")
        contactsEnabled = d.bool(forKey: "contactsEnabled")
        checkUpdates = d.bool(forKey: "checkUpdates")
        aiTextbook = d.bool(forKey: "aiTextbook")
        aiMyStyle = d.bool(forKey: "aiMyStyle")
        learnNames = d.bool(forKey: "learnNames")
        implicitUndo = d.bool(forKey: "implicitUndo")
        clipboardHistory = d.bool(forKey: "clipboardHistory")
        clipboardAssist = d.bool(forKey: "clipboardAssist")
        appLayouts = d.dictionary(forKey: "appLayouts") as? [String: String] ?? [:]
        appLayoutLocks = d.stringArray(forKey: "appLayoutLocks") ?? []
        rememberAppLayout = d.object(forKey: "rememberAppLayout") as? Bool ?? true
        let ctrlOpt = CGEventFlags([.maskControl, .maskAlternate]).rawValue
        hkUndo = Self.load(d, "hkUndo") ?? Hotkey(keyCode: 6, mods: ctrlOpt)      // ⌃⌥Z
        hkConvert = Self.load(d, "hkConvert") ?? Hotkey(keyCode: 7, mods: ctrlOpt) // ⌃⌥X
        hkPause = Self.load(d, "hkPause") ?? Hotkey(keyCode: 35, mods: ctrlOpt)    // ⌃⌥P
        hkCase = Self.load(d, "hkCase") ?? Hotkey(keyCode: 15, mods: ctrlOpt)      // ⌃⌥R
        hkApp = Self.load(d, "hkApp") ?? Hotkey(keyCode: 14, mods: ctrlOpt)        // ⌃⌥E
        hkSubtitle = Self.load(d, "hkSubtitle") ?? Hotkey(keyCode: 17, mods: ctrlOpt) // ⌃⌥T
        hkClipboard = Self.load(d, "hkClipboard") ?? Hotkey(keyCode: 9, mods: ctrlOpt) // ⌃⌥V
        hkSpell = Self.load(d, "hkSpell") ?? Hotkey(keyCode: 8, mods: ctrlOpt)   // ⌃⌥C
        translateOnSelect = d.object(forKey: "translateOnSelect") as? Bool ?? true
        let native = d.string(forKey: "translateNative") ?? TranslateLang.systemNative
        translateNative = native
        translateSecond = d.string(forKey: "translateSecond") ?? (native == "en" ? "es" : "en")
        translateGoogle = d.bool(forKey: "translateGoogle")
        translateBack = d.object(forKey: "translateBack") as? Bool ?? true
        translateFont = min(28, max(11, d.object(forKey: "translateFont") as? Double ?? 13))
        hkTranslate = Self.load(d, "hkTranslate") ?? Hotkey(keyCode: 2, mods: CGEventFlags.maskAlternate.rawValue) // ⌥D
        hkAcceptWord = Self.load(d, "hkAcceptWord") ?? Hotkey(keyCode: 48, mods: 0) // Tab
        hkAcceptAll = Self.load(d, "hkAcceptAll") ?? Hotkey(keyCode: 48, mods: CGEventFlags.maskShift.rawValue) // ⇧Tab
        hkNextVariant = Self.load(d, "hkNextVariant") ?? Hotkey(keyCode: 48, mods: CGEventFlags.maskAlternate.rawValue) // ⌥Tab
        hkHide = Self.load(d, "hkHide") ?? Hotkey(keyCode: 53, mods: 0)            // Esc
        hkUndoInsert = Self.load(d, "hkUndoInsert") ?? Hotkey(keyCode: 51, mods: ctrlOpt) // ⌃⌥⌫
        hkToggleAI = Self.load(d, "hkToggleAI") ?? Hotkey(keyCode: 0, mods: ctrlOpt)      // ⌃⌥A
    }

    /// Virtual machines and remote desktops: the system inside has its own keyboard handling (maybe its own ExoKey).
    /// Fixing words there too made two ExoKeys fight, and a re-sent space got stuck in Parallels (endless spaces).
    static let remoteAppPrefixes = ["com.parallels.", "com.vmware.", "com.utmapp.", "org.virtualbox.", "com.microsoft.rdc",
                                    "com.citrix.", "com.teamviewer.", "com.anydesk.", "com.realvnc.", "com.apple.ScreenSharing",
                                    "com.osxvnc.", "com.jump.", "com.parsec."]
    static func isRemote(_ bundleID: String) -> Bool { remoteAppPrefixes.contains { bundleID.hasPrefix($0) } }

    func isAIExcluded(_ bundleID: String) -> Bool {
        if Self.isRemote(bundleID) { return true }
        return aiExcludedApps.contains { $0.hasSuffix("*") ? bundleID.hasPrefix(String($0.dropLast())) : $0 == bundleID }
    }

    private func save(_ h: Hotkey, _ k: String) { d.set(try? JSONEncoder().encode(h), forKey: k) }
    private static func load(_ d: UserDefaults, _ k: String) -> Hotkey? {
        d.data(forKey: k).flatMap { try? JSONDecoder().decode(Hotkey.self, from: $0) }
    }

    var autostart: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("ExoKey autostart: \(error)")
            }
        }
    }
}
