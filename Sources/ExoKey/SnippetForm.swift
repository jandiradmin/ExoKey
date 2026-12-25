import AppKit
import SwiftUI

/// Puts a ready text in place of its ";name"; asks for its fields first, in a small window at the caret.
final class Snippets {
    static let shared = Snippets()

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { Snippets.shared.close() }
        override func resignKey() {
            super.resignKey()
            // a click elsewhere may have moved the caret: nothing is erased there
            DispatchQueue.main.async { if self.isVisible, !self.isKeyWindow { Snippets.shared.close() } }
        }
        override func performKeyEquivalent(with e: NSEvent) -> Bool {
            if e.modifierFlags.intersection([.command, .option, .control, .shift]) == .command {
                let actions: [UInt16: Selector] = [8: #selector(NSText.copy(_:)), 9: #selector(NSText.paste(_:)), 7: #selector(NSText.cut(_:)),
                                                   0: #selector(NSText.selectAll(_:)), 6: Selector(("undo:"))]
                if let a = actions[e.keyCode], NSApp.sendAction(a, to: nil, from: self) { return true }
            }
            return super.performKeyEquivalent(with: e)
        }
    }

    private var panel: Panel?
    private var target: NSRunningApplication?
    /// The last text put in and the ";name" it replaced, until the next key (undo).
    private var applied: (text: String, typed: String)?

    var isAsking: Bool { panel?.isVisible == true }

    /// `typed`: the ";name" as it is on screen.
    func expand(_ s: Snippet, typed: String) {
        let fields = SnippetText.fields(s.text)
        if fields.isEmpty { insert(s, values: [:], typed: typed); return }
        DispatchQueue.main.async { self.ask(s, fields, typed: typed) }
    }

    func ask(_ s: Snippet, _ fields: [SnippetText.Field], typed: String, focus: Bool = true) {
        close()
        target = NSWorkspace.shared.frontmostApplication
        let view = SnippetFormView(name: s.name, fields: fields, text: s.text, lang: lang(s), done: { [weak self] values in
            guard let self else { return }
            let app = self.target
            self.close()
            // the keyboard goes back to the app under the window
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                guard !typed.isEmpty, NSWorkspace.shared.frontmostApplication?.processIdentifier == app?.processIdentifier else { return }
                self.insert(s, values: values, typed: typed)
            }
        }, cancel: { [weak self] in self?.close() })
        let host = NSHostingView(rootView: view)
        let p = Panel(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .popUpMenu
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isReleasedWhenClosed = false
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = host
        p.setFrameOrigin(place(host.fittingSize))
        panel = p
        if focus { p.makeKeyAndOrderFront(nil) } else { p.orderFrontRegardless() }
        Log.write("snippet: asks for \(fields.count) fields")
    }

    func close() {
        let p = panel
        panel = nil
        p?.orderOut(nil)
    }

    private func lang(_ s: Snippet) -> Lang { SnippetText.lang(of: s.text, fallback: LayoutManager.shared.currentLang ?? Lang(rawValue: L.lang.rawValue) ?? .en) }

    private func insert(_ s: Snippet, values: [String: String], typed: String) {
        let text = SnippetText.fill(s.text, values: values, lang: lang(s))
        guard !text.isEmpty else { return }
        Injector.backspaces(typed.count)
        // a typed line break would send the message in a chat; a long text is slow to type
        if text.contains(where: \.isNewline) || text.count > 200 { Selection.paste(text) } else { Injector.type(text) }
        Engine.shared.inserted(text)
        applied = (text, typed)
        Log.write("snippet: inserted len=\(text.count) fields=\(values.count)")
    }

    func forget() { applied = nil }

    func undoLast() -> Bool {
        guard let a = applied else { return false }
        applied = nil
        Injector.backspaces(a.text.count)
        Injector.type(a.typed)
        Log.write("snippet: undone")
        return true
    }

    /// Under the caret, over it when there is no room.
    private func place(_ size: NSSize) -> NSPoint {
        let primaryH = NSScreen.screens.first?.frame.height ?? 0
        let r = CaretLocator.caretRect() ?? CaretLocator.fieldRect()
        let m = NSEvent.mouseLocation
        let x0 = r?.minX ?? m.x, bottom = r.map { primaryH - $0.maxY } ?? m.y, top = r.map { primaryH - $0.minY } ?? m.y
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: x0, y: bottom)) }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        var y = bottom - size.height - 6
        if y < screen.minY { y = top + 6 }
        return NSPoint(x: min(max(x0, screen.minX + 4), screen.maxX - size.width - 4), y: min(max(y, screen.minY + 4), screen.maxY - size.height - 4))
    }
}

private struct SnippetFormView: View {
    let name: String
    let fields: [SnippetText.Field]
    let text: String
    let lang: Lang
    let done: ([String: String]) -> Void
    let cancel: () -> Void
    @State private var values: [String]
    @FocusState private var focus: Int?

    init(name: String, fields: [SnippetText.Field], text: String, lang: Lang, done: @escaping ([String: String]) -> Void, cancel: @escaping () -> Void) {
        self.name = name; self.fields = fields; self.text = text; self.lang = lang; self.done = done; self.cancel = cancel
        _values = State(initialValue: fields.map(\.preset))
    }

    private var filled: [String: String] { Dictionary(uniqueKeysWithValues: zip(fields.map(\.name), values)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(";" + name).font(.headline)
            ForEach(fields.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 3) {
                    Text(fields[i].name).font(.caption).foregroundStyle(.secondary)
                    TextField("", text: $values[i])
                        .textFieldStyle(.roundedBorder)
                        .focused($focus, equals: i)
                        .onSubmit { if i + 1 < fields.count { focus = i + 1 } else { done(filled) } }
                }
            }
            Text(SnippetText.fill(text, values: filled, lang: lang))
                .font(.caption).foregroundStyle(.secondary).lineLimit(5, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            HStack {
                Text(L.t("snip.keys")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L.t("dict.cancel"), action: cancel).controlSize(.small)
                Button(L.t("tr.insert")) { done(filled) }.controlSize(.small).buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .frame(width: 380)
        .background(RoundedRectangle(cornerRadius: 10).fill(.regularMaterial))
        .onAppear { DispatchQueue.main.async { focus = 0 } }
    }
}

/// Settings: the list of ready texts and the one being edited.
struct SnippetsEditor: View {
    @ObservedObject private var s = Settings.shared
    @State private var selected: UUID?

    private var index: Int? { s.snippets.firstIndex { $0.id == selected } }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 6) {
                // not a List: inside a Form it takes all the height and hides the buttons under it
                ScrollView {
                    VStack(spacing: 1) {
                        ForEach(s.snippets) { x in
                            Text(x.name.isEmpty ? L.t("snip.new") : ";" + x.name).lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 5).fill(x.id == selected ? Color.accentColor.opacity(0.35) : .clear))
                                .contentShape(Rectangle())
                                .onTapGesture { selected = x.id }
                                .accessibilityAddTraits(x.id == selected ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(4)
                }
                .frame(height: 210)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
                HStack {
                    Button { let n = Snippet(); s.snippets.append(n); selected = n.id } label: { Image(systemName: "plus") }.help(L.t("dict.add"))
                    Button { if let i = index { s.snippets.remove(at: i); selected = s.snippets.last?.id } } label: { Image(systemName: "minus") }
                        .disabled(index == nil).help(L.t("dict.delete"))
                    Spacer()
                }
            }
            .frame(width: 170)
            if let i = index {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Text(";").font(.system(size: 13, design: .monospaced))
                        TextField("", text: Binding(get: { i < s.snippets.count ? s.snippets[i].name : "" },
                                                    set: { if i < s.snippets.count { s.snippets[i].name = SnippetText.cleanName($0) } }),
                                  prompt: Text(L.t("snip.name")))
                            .labelsHidden().textFieldStyle(.roundedBorder).font(.system(size: 13, design: .monospaced))
                    }
                    if s.snippets.contains(where: { $0.id != selected && !$0.name.isEmpty && $0.name.lowercased() == s.snippets[i].name.lowercased() }) {
                        Text(L.t("dict.duplicate")).font(.caption).foregroundStyle(.orange)
                    }
                    TextEditor(text: Binding(get: { i < s.snippets.count ? s.snippets[i].text : "" },
                                             set: { if i < s.snippets.count { s.snippets[i].text = $0 } }))
                        .font(.system(size: 13))
                        .frame(height: 176)
                    HStack {
                        ForEach([("snip.field", "snip.fieldText"), ("snip.date", ""), ("snip.time", "")], id: \.0) { title, field in
                            Button(L.t(title)) {
                                s.snippets[i].text += field.isEmpty ? (title == "snip.date" ? "{date}" : "{time}") : "{\(L.t(field))}"
                            }
                            .controlSize(.small)
                        }
                    }
                }
            } else {
                Text(L.t("snip.empty")).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 210)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 4)
        .onAppear { if selected == nil { selected = s.snippets.first?.id } }
    }
}
