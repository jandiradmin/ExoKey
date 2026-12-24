import AppKit
import Carbon
import ApplicationServices
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var permTimer: Timer?
    private var bag: Set<AnyCancellable> = []
    private var settingsWindow: NSWindow?
    private var dictWindow: NSWindow?
    private let settings = Settings.shared

    func applicationDidFinishLaunching(_ n: Notification) {
        // only one ExoKey at a time (a second copy, e.g. from the build folder, would fight over the keyboard)
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if !others.isEmpty {
            Log.write("another ExoKey is running (\(others.map { $0.bundleURL?.path ?? "?" })), quitting this one")
            NSApp.terminate(nil)
            return
        }
        NSApp.appearance = NSAppearance(named: .darkAqua)
        _ = UserStore.shared
        _ = LayoutManager.shared
        Updater.shared.start()
        ClipboardHistory.shared.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.showThanksIfNeeded() }
        let engine = Engine.shared
        engine.onStateChange = { [weak self] in self?.updateStatus() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateStatus()

        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("app.exokey.dumpContext"),
                                                            object: nil, queue: .main) { _ in Predictor.shared.debugDump() }
        // scripted checks of the updater (same as the menu items)
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("app.exokey.checkUpdates"),
                                                            object: nil, queue: .main) { _ in Updater.shared.check(manual: true) }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("app.exokey.installUpdate"),
                                                            object: nil, queue: .main) { _ in Updater.shared.install() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in
            self?.updateExcluded()
            Engine.shared.reset()
            Engine.shared.holdUntilSpace = false
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Predictor.shared.hide()
            LayoutBadge.shared.hide()
            if Settings.shared.aiEnabled {
                Predictor.shared.enableAccessibility(for: app)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { WindowContext.shared.refresh(maxAge: 0) }
            }
            self?.restoreLayout(for: app?.bundleIdentifier)
        }
        NotificationCenter.default.addObserver(forName: .exoLayoutChanged, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { LayoutBadge.shared.flash() }
        }
        _ = NameCase.shared
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { SpellFix.shared.warmUp() }
        settings.$excludedApps.sink { [weak self] _ in DispatchQueue.main.async { self?.updateExcluded() } }.store(in: &bag)
        settings.$appLayouts.sink { [weak self] _ in DispatchQueue.main.async { self?.updateExcluded() } }.store(in: &bag)
        settings.$appLayoutLocks.sink { [weak self] _ in DispatchQueue.main.async { self?.updateExcluded() } }.store(in: &bag)
        settings.$enabled.sink { [weak self] _ in DispatchQueue.main.async { self?.updateStatus() } }.store(in: &bag)
        updateExcluded()

        if settings.notifications { Notifier.requestAuthorization() }
        if settings.aiEnabled { AIModel.shared.start() }
        startTapOrAskPermission()
        let t = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.checkSecureInput() }
        t.tolerance = 2
        if !settings.firstRunDone {
            settings.firstRunDone = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.openSettings() }
        }
    }

    func applicationWillTerminate(_ n: Notification) { AIModel.shared.stop() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    // MARK: Password protection left on by another app

    /// Secure input (password protection) stayed on after the user went to another app: macOS then gives key presses
    /// to nobody, so ExoKey is blind. Whose fault it is can't be asked: kCGSSessionSecureInputPID names whatever app
    /// is in front (seen 2026-12-23). The best guess is the app that was in front when it came on.
    private var secureStuck = false
    private var secureFrom: (app: NSRunningApplication?, known: Bool)?
    private var secureSwitched = false
    private var secureFront: (pid: pid_t, ticks: Int) = (0, 0)
    private var secureChecked = false

    private func checkSecureInput() {
        defer { secureChecked = true }
        let locked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] != nil
        if locked { return }        // the lock screen has its own password field: says nothing about before
        guard IsSecureEventInputEnabled() else {
            secureFrom = nil; secureSwitched = false; secureFront = (0, 0)
            if secureStuck { secureStuck = false; Log.write("secure input: off again"); updateStatus() }
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        let pid = front?.processIdentifier ?? 0
        // already on at launch: nobody knows since when
        if secureFrom == nil { secureFrom = (front, secureChecked); secureSwitched = !secureChecked }
        if pid != secureFrom?.app?.processIdentifier { secureSwitched = true }
        secureFront = secureFront.pid == pid ? (pid, secureFront.ticks + 1) : (pid, 1)
        // in another app for two checks, and not in a password field there
        guard !secureStuck, secureSwitched, secureFront.ticks >= 2, !FieldGuard.focusedIsSensitive() else { return }
        secureStuck = true
        Log.write("secure input: stuck on, no keys reach ExoKey; came on in \(secureFrom?.known == true ? secureFrom?.app?.bundleIdentifier ?? "?" : "unknown")")
        Notifier.show(L.t("secure.title") + ". " + secureAdvice)
        updateStatus()
    }

    private var secureAdvice: String {
        if let f = secureFrom, f.known, let n = f.app?.localizedName { return L.t("secure.app", n) }
        return L.t("secure.unknown")
    }

    @objc private func explainSecureInput() {
        let a = NSAlert()
        a.messageText = L.t("secure.title")
        a.informativeText = secureAdvice
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }

    // MARK: Permissions

    private var hasPermissions: Bool { AXIsProcessTrusted() }

    private func startTapOrAskPermission() {
        Log.write("launch: AX=\(AXIsProcessTrusted()) listen=\(CGPreflightListenEventAccess()) post=\(CGPreflightPostEventAccess())")
        if hasPermissions, KeyTap.shared.start() {
            Log.write("tap started")
            updateStatus()
            return
        }
        Log.write("tap not started, asking permissions")
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
        showPermissionAlert()
        permTimer?.invalidate()
        permTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard let self = self else { return }
            if self.hasPermissions, KeyTap.shared.start() {
                Log.write("tap started after permission")
                t.invalidate()
                self.updateStatus()
            }
        }
    }

    private func showPermissionAlert() {
        let a = NSAlert()
        a.messageText = L.t("perm.title")
        a.informativeText = L.t("perm.text")
        a.addButton(withTitle: L.t("perm.open"))
        a.addButton(withTitle: L.t("perm.later"))
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }

    // MARK: Layout per app

    private var frontID: String?

    /// Leaving an app remembers its layout; coming back selects the app's assigned layout if it has one,
    /// otherwise the layout it was left with.
    private func restoreLayout(for id: String?) {
        let s = Settings.shared
        var last = UserDefaults.standard.dictionary(forKey: "appLastLayouts") as? [String: String] ?? [:]
        if let prev = frontID, prev != id, !Settings.isRemote(prev), let cur = LayoutManager.shared.currentLang {
            last[prev] = cur.rawValue
            UserDefaults.standard.set(last, forKey: "appLastLayouts")
        }
        frontID = id
        // a virtual machine syncs the Mac layout with the one inside (Parallels): choosing it here fought the guest
        // (and its own ExoKey) — the layout went en → ru → en on every switch
        guard let id, !Settings.isRemote(id) else { return }
        let target = s.appLayouts[id].flatMap(Lang.init(rawValue:))
            ?? (s.rememberAppLayout ? last[id].flatMap(Lang.init(rawValue:)) : nil)
        if let l = target, l != LayoutManager.shared.currentLang {
            LayoutManager.shared.select(l)
            Log.write("layout -> \(l.rawValue) on returning to \(id)")
            updateStatus()
            // macOS may switch the layout back right after the app comes forward (the log showed iTerm2 going
            // ru → en within 20 ms); one more try when it settles, unless the user switched apps meanwhile
            let activated = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard self?.frontID == id, let now = LayoutManager.shared.currentLang, now != l else { return }
                // the user already pressed something here (⌃Space, letters): their layout wins
                guard Engine.shared.lastUserInput < activated else {
                    Log.write("layout: \(id) is \(now.rawValue) after a user key — left as is")
                    return
                }
                Log.write("layout: \(id) came back as \(now.rawValue), selecting \(l.rawValue) again (secure input: \(IsSecureEventInputEnabled()))")
                LayoutManager.shared.select(l)
                self?.updateStatus()
            }
        }
    }

    // MARK: Status

    private func updateExcluded() {
        let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        Engine.shared.appOff = settings.excludedApps.contains(id) || Settings.isRemote(id)
        Engine.shared.appChanged()
        Engine.shared.lockedLang = settings.appLayoutLocks.contains(id) ? settings.appLayouts[id].flatMap(Lang.init(rawValue:)) : nil
        Engine.shared.preferredLang = settings.appLayouts[id].flatMap(Lang.init(rawValue:))
    }

    func updateStatus() {
        guard let b = statusItem?.button else { return }
        let engine = Engine.shared
        var title = engine.statusLang?.short ?? "—"
        if !KeyTap.shared.isRunning || secureStuck { title = "⚠︎ " + title }
        else if !settings.enabled { title = "⏸ " + title }
        else if engine.sleeping { title = "z " + title }
        b.title = title
        b.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold)
        b.toolTip = "ExoKey"
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let engine = Engine.shared
        if !KeyTap.shared.isRunning {
            menu.addItem(item(L.t("menu.permissions"), #selector(askPermissions)))
            menu.addItem(.separator())
        }
        if secureStuck {
            menu.addItem(item("⚠︎ " + L.t("secure.title") + "…", #selector(explainSecureInput)))
            menu.addItem(.separator())
        }
        if let u = Updater.shared.available {
            let up = item(L.t(Updater.shared.installing ? "upd.downloading" : "menu.update", u.version), #selector(installUpdate))
            up.isEnabled = !Updater.shared.installing
            menu.addItem(up)
            menu.addItem(.separator())
        }
        let en = item(L.t("menu.enabled"), #selector(toggleEnabled), key: settings.hkPause)
        en.state = settings.enabled ? .on : .off
        menu.addItem(en)
        if settings.enabled && engine.sleeping {
            let s = NSMenuItem(title: L.t("menu.sleep"), action: nil, keyEquivalent: "")
            s.isEnabled = false
            menu.addItem(s)
        }
        menu.addItem(item(L.t("menu.undo"), #selector(undo), key: settings.hkUndo))
        menu.addItem(item(L.t("menu.convert"), #selector(convert), key: settings.hkConvert))
        menu.addItem(item(L.t("menu.case"), #selector(changeCase), key: settings.hkCase))
        menu.addItem(item(L.t("menu.spell"), #selector(spellFix), key: settings.hkSpell))
        menu.addItem(.separator())
        if let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier,
           id != Bundle.main.bundleIdentifier {
            let name = app.localizedName ?? id
            let sub = NSMenu()
            let current = settings.appLayouts[id]
            let none = NSMenuItem(title: L.t("menu.appLayout.none"), action: #selector(setAppLayout(_:)), keyEquivalent: "")
            none.target = self
            none.representedObject = [id, ""]
            none.state = current == nil ? .on : .off
            sub.addItem(none)
            for l in Lang.allCases where LayoutManager.shared.layouts[l] != nil {
                let it = NSMenuItem(title: L.langName(l), action: #selector(setAppLayout(_:)), keyEquivalent: "")
                it.target = self
                it.representedObject = [id, l.rawValue]
                it.state = current == l.rawValue ? .on : .off
                sub.addItem(it)
            }
            sub.addItem(.separator())
            let lock = NSMenuItem(title: L.t("set.appLayouts.lock"), action: #selector(toggleAppLock(_:)), keyEquivalent: "")
            lock.target = self
            lock.representedObject = id
            lock.state = settings.appLayoutLocks.contains(id) ? .on : .off
            lock.isEnabled = current != nil
            sub.addItem(lock)
            sub.addItem(.separator())
            // quick exclusions for this app: ExoKey does nothing here / no autocomplete here
            let ex = NSMenuItem(title: L.t("menu.excludeApp"), action: #selector(toggleExcluded(_:)), keyEquivalent: "")
            ex.target = self; ex.representedObject = id
            ex.state = settings.excludedApps.contains(id) ? .on : .off
            sub.addItem(ex)
            let exAI = NSMenuItem(title: L.t("menu.excludeAI"), action: #selector(toggleExcludedAI(_:)), keyEquivalent: "")
            exAI.target = self; exAI.representedObject = id
            exAI.state = settings.isAIExcluded(id) ? .on : .off
            sub.addItem(exAI)
            let parent = NSMenuItem(title: L.t("menu.appLayout", name), action: nil, keyEquivalent: "")
            parent.submenu = sub
            menu.addItem(parent)
        }
        if settings.clipboardHistory { menu.addItem(clipboardMenuItem()) }
        menu.addItem(statsMenuItem())
        menu.addItem(item(L.t("menu.dictionary"), #selector(openDictionary)))
        menu.addItem(item(L.t("menu.settings"), #selector(openSettings)))
        let au = item(L.t("menu.autostart"), #selector(toggleAutostart))
        au.state = settings.autostart ? .on : .off
        menu.addItem(au)
        menu.addItem(.separator())
        if Self.donateURL != nil { menu.addItem(item(L.t("menu.donate"), #selector(donate))) }
        menu.addItem(item(L.t("menu.site"), #selector(openSite)))
        menu.addItem(item(L.t("menu.restart"), #selector(restartApp)))
        menu.addItem(item(L.t("menu.checkUpdates"), #selector(checkUpdates)))
        menu.addItem(item(L.t("menu.about"), #selector(about)))
        menu.addItem(item(L.t("menu.quit"), #selector(quit)))
    }

    private func item(_ title: String, _ sel: Selector, key: Hotkey? = nil) -> NSMenuItem {
        let t = key.map { "\(title)    \($0.display)" } ?? title
        let i = NSMenuItem(title: t, action: sel, keyEquivalent: "")
        i.target = self
        return i
    }

    /// Recent copies: a click pastes one into the app you were typing in.
    private func clipboardMenuItem() -> NSMenuItem {
        let sub = NSMenu()
        let items = ClipboardHistory.shared.items.prefix(15)
        if items.isEmpty {
            let i = NSMenuItem(title: L.t("clip.empty"), action: nil, keyEquivalent: "")
            i.isEnabled = false
            sub.addItem(i)
        }
        for (n, it) in items.enumerated() {
            var t = it.text.replacingOccurrences(of: "\n", with: " ⏎ ")
            if t.count > 70 { t = String(t.prefix(70)) + "…" }
            let i = NSMenuItem(title: t, action: #selector(pasteClip(_:)), keyEquivalent: "")
            i.target = self
            i.tag = n
            i.toolTip = String(it.text.prefix(500))
            sub.addItem(i)
        }
        sub.addItem(.separator())
        let hint = NSMenuItem(title: L.t("clip.menuHint", settings.hkClipboard.display), action: nil, keyEquivalent: "")
        hint.isEnabled = false
        sub.addItem(hint)
        let clear = NSMenuItem(title: L.t("set.clipboardClear"), action: #selector(clearClips), keyEquivalent: "")
        clear.target = self
        clear.isEnabled = !items.isEmpty
        sub.addItem(clear)
        let parent = NSMenuItem(title: "\(L.t("hk.clipboard"))    \(settings.hkClipboard.display)", action: nil, keyEquivalent: "")
        parent.submenu = sub
        return parent
    }

    @objc private func pasteClip(_ sender: NSMenuItem) {
        let items = ClipboardHistory.shared.items
        guard sender.tag < items.count else { return }
        ClipboardHistory.shared.paste(items[sender.tag].text, delay: 0.3)
    }

    @objc private func clearClips() { ClipboardHistory.shared.clear() }

    private func statsMenuItem() -> NSMenuItem {
        let sub = NSMenu()
        func line(_ s: String) { let i = NSMenuItem(title: s, action: nil, keyEquivalent: ""); i.isEnabled = false; sub.addItem(i) }
        let shown = Stats.get(.aiShown), hit = Stats.get(.aiHitWords), acc = Stats.get(.aiAccepted)
        line(L.t("stats.ai", "\(shown)") + " · " + L.t("stats.aiHit", "\(hit)") + " · " + L.t("stats.accepted", "\(acc) (\(Stats.pct(acc, shown)))"))
        let ss = Stats.get(.spellShown), sa = Stats.get(.spellAccepted), su = Stats.get(.spellUndone)
        line(L.t("stats.spell", "\(ss)") + " · " + L.t("stats.accepted", "\(sa) (\(Stats.pct(sa, max(ss, sa))))") + " · " + L.t("stats.undone", "\(su)"))
        let lf = Stats.get(.layoutFixed), lu = Stats.get(.layoutUndone)
        line(L.t("stats.layout", "\(lf)") + " · " + L.t("stats.undone", "\(lu) (\(Stats.pct(lu, lf)))"))
        if Stats.get(.contactInserted) > 0 { line(L.t("stats.contacts", "\(Stats.get(.contactInserted))")) }
        if let d = Stats.since {
            let f = DateFormatter(); f.dateStyle = .medium
            line(L.t("stats.since", f.string(from: d)))
        }
        sub.addItem(.separator())
        let r = NSMenuItem(title: L.t("stats.reset"), action: #selector(resetStats), keyEquivalent: "")
        r.target = self
        sub.addItem(r)
        let parent = NSMenuItem(title: L.t("stats.title"), action: nil, keyEquivalent: "")
        parent.submenu = sub
        return parent
    }

    @objc private func resetStats() { Stats.reset() }

    @objc private func toggleExcluded(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if settings.excludedApps.contains(id) { settings.excludedApps.removeAll { $0 == id } } else { settings.excludedApps.append(id) }
        Engine.shared.reset()
    }

    @objc private func toggleExcludedAI(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if settings.aiExcludedApps.contains(id) { settings.aiExcludedApps.removeAll { $0 == id } } else { settings.aiExcludedApps.append(id) }
        Predictor.shared.hide()
    }

    @objc private func toggleAppLock(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if settings.appLayoutLocks.contains(id) { settings.appLayoutLocks.removeAll { $0 == id } }
        else { settings.appLayoutLocks.append(id) }
    }

    @objc private func setAppLayout(_ sender: NSMenuItem) {
        guard let v = sender.representedObject as? [String], v.count == 2 else { return }
        if v[1].isEmpty {
            settings.appLayouts[v[0]] = nil
        } else {
            settings.appLayouts[v[0]] = v[1]
            if let l = Lang(rawValue: v[1]) { LayoutManager.shared.select(l); updateStatus() }
        }
    }

    @objc private func askPermissions() { startTapOrAskPermission() }
    @objc private func toggleEnabled() { settings.enabled.toggle(); Engine.shared.reset(); updateStatus() }
    @objc private func toggleAutostart() { settings.autostart.toggle() }
    // menu closes first, then the action goes to the app the user was typing in
    private func afterMenu(_ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: f) }
    @objc private func undo() { afterMenu { Engine.shared.undo() } }
    @objc private func convert() { afterMenu { Engine.shared.convert() } }
    @objc private func changeCase() { afterMenu { Selection.changeCase() } }
    @objc private func spellFix() { afterMenu { Engine.shared.spellFix() } }
    @objc private func quit() { NSApp.terminate(nil) }

    /// Donation link (Buy Me a Coffee) (Info.plist "ExoKeyDonateURL"); the button is hidden while it is empty.
    static var donateURL: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "ExoKeyDonateURL") as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }
    static let siteURL = URL(string: "https://exokey.top")!
    @objc private func openSite() { NSWorkspace.shared.open(Self.siteURL) }
    @objc private func donate() { if let u = Self.donateURL { NSWorkspace.shared.open(u) } }

    /// Restart from the menu: the new process says thank you (with a donate button).
    @objc private func restartApp() {
        UserDefaults.standard.set(true, forKey: "showThanks")
        let path = Bundle.main.bundleURL.path
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; open \"\(path)\""]
        try? p.run()
        Log.write("restart from menu")
        NSApp.terminate(nil)
    }

    private func showThanksIfNeeded() {
        let d = UserDefaults.standard
        guard d.bool(forKey: "showThanks") else { return }
        d.set(false, forKey: "showThanks")
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = L.t("thanks.title")
        a.informativeText = L.t("thanks.text")
        a.icon = NSApp.applicationIconImage
        if Self.donateURL != nil { a.addButton(withTitle: L.t("menu.donate")) }
        a.addButton(withTitle: L.t("thanks.close"))
        if Self.donateURL != nil, a.runModal() == .alertFirstButtonReturn { donate() }
        else if Self.donateURL == nil { a.runModal() }
    }

    @objc private func installUpdate() { Updater.shared.install() }
    @objc private func checkUpdates() { Updater.shared.check(manual: true) }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "ExoKey",
            .applicationVersion: Updater.currentVersion,
            .version: "build " + Updater.currentBuild,
            .credits: NSAttributedString(string: "Layout switcher for English, Russian, Ukrainian.\nDictionaries: FrequencyWords (CC BY-SA 4.0), LibreOffice hunspell dictionaries."),
        ])
    }

    @objc private func openSettings() {
        settingsWindow = show(settingsWindow, title: L.t("set.title"), view: SettingsView(), size: NSSize(width: 560, height: 640))
    }

    @objc private func openDictionary() {
        dictWindow = show(dictWindow, title: L.t("dict.title"), view: DictionaryView(), size: NSSize(width: 760, height: 560))
    }

    private func show<V: View>(_ existing: NSWindow?, title: String, view: V, size: NSSize) -> NSWindow {
        if let w = existing {
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            return w
        }
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
        w.title = title
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: .darkAqua)
        w.contentViewController = NSHostingController(rootView: view.preferredColorScheme(.dark))
        w.setContentSize(size)
        w.center()
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        return w
    }
}
