import XCTest

/// The test robot: taps ExoKey keys on the real iPhone and checks what reached the text.
/// Run: ios/run_typing_test.sh  (the ExoKey keyboard must be the selected keyboard in the app's field)
final class TypingTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launch()
    }

    private func field() -> XCUIElement {
        let f = app.descendants(matching: .any)["testField"].firstMatch
        for _ in 0..<8 where !(f.exists && f.isHittable) { app.swipeUp() }      // the form is longer than the screen
        XCTAssertTrue(f.waitForExistence(timeout: 5), "no test field")
        f.tap()
        sleep(1)
        // the system keyboard is up: the globe goes to ExoKey (its space key is named "␣")
        for _ in 0..<6 where !key("␣").exists {
            let globe = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'next keyboard' OR identifier ==[c] 'next keyboard' OR label ==[c] 'emoji'")).firstMatch
            guard globe.exists else {                    // no keyboard yet: the tap missed the field
                if !f.isHittable { app.swipeUp() }
                f.tap(); sleep(1)
                continue
            }
            globe.tap(); sleep(1)
            if app.buttons["Continue"].exists { app.buttons["Continue"].tap(); sleep(1) }
        }
        return f
    }

    private func key(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    private func text(_ f: XCUIElement) -> String { (f.value as? String) ?? "" }

    /// Lists what the robot can see of the keyboard (first run: are the keys visible at all?).
    func test0_seeKeys() {
        let f = field()
        f.tap()
        sleep(1)
        let keys = app.descendants(matching: .key)
        print("ROBOT keys visible: \(keys.count)")
        for i in 0..<min(keys.count, 60) { print("ROBOT key \(keys.element(boundBy: i).label) \(keys.element(boundBy: i).frame)") }
        if keys.count == 0 { print(app.debugDescription) }
    }

    /// The same key N times, as fast as the robot can: every tap must reach the text.
    func test1_sameKey() {
        let f = field()
        f.tap()
        sleep(1)
        let k = key("о")
        XCTAssertTrue(k.waitForExistence(timeout: 3), "key о not found")
        let before = text(f).filter { $0 == "о" }.count
        let start = Date()
        let n = 30
        // coordinates, so the robot doesn't look the key up again before every tap
        let c = k.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        for _ in 0..<n { c.tap() }
        let dt = Date().timeIntervalSince(start)
        sleep(1)
        let got = text(f).filter { $0 == "о" }.count - before
        print("ROBOT sameKey: tapped \(n) in \(String(format: "%.1f", dt)) s (\(String(format: "%.1f", Double(n) / dt))/s), reached text \(got)")
    }

    /// The same key, fast: the robot's own multi-tap (much faster than separate taps).
    func test3_fastSameKey() {
        let f = field()
        f.tap()
        sleep(1)
        let k = key("о")
        XCTAssertTrue(k.waitForExistence(timeout: 3), "key о not found")
        var total = 0, reached = 0
        for n in [10, 10, 10, 10, 10] {
            let before = text(f).filter { $0 == "о" }.count
            let start = Date()
            k.tap(withNumberOfTaps: n, numberOfTouches: 1)
            let dt = Date().timeIntervalSince(start)
            sleep(1)
            let got = text(f).filter { $0 == "о" }.count - before
            print("ROBOT fast: \(n) taps in \(String(format: "%.2f", dt)) s, reached text \(got)")
            total += n; reached += got
        }
        print("ROBOT fast total: \(reached) of \(total) (lost \(total - reached))")
    }

    /// A phrase with spaces: letters and spaces must all arrive, in order.
    func test2_phrase() {
        let f = field()
        f.tap()
        sleep(1)
        let phrase = "привет как дела у тебя все хорошо"
        let start = Date()
        var coords: [Character: XCUICoordinate] = [:]
        for ch in Set(phrase) {
            let k = key(ch == " " ? "␣" : String(ch))
            if k.exists { coords[ch] = k.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)) }
        }
        for ch in phrase { coords[ch]?.tap() }
        let dt = Date().timeIntervalSince(start)
        sleep(1)
        let t = text(f)
        print("ROBOT phrase: \(phrase.count) taps in \(String(format: "%.1f", dt)) s (\(String(format: "%.1f", Double(phrase.count) / dt))/s)")
        print("ROBOT phrase result: «\(t)»")
    }

    /// The Russian layout must be on: otherwise swipe along the space bar.
    private func ensureRussian() {
        for _ in 0..<3 {
            if key("й").exists { return }
            let sp = key("␣")
            guard sp.exists else { return }
            let from = sp.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            from.press(forDuration: 0.01, thenDragTo: sp.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0)
            sleep(1)
        }
    }

    /// Types `phrase` with exact timing: a new key every `every` s, each held `hold` s (hold > every = two thumbs overlap).
    /// Returns what reached the text.
    private func typeFast(_ phrase: String, every: Double, hold: Double, _ f: XCUIElement) -> String {
        ensureRussian()
        var centers: [Character: CGPoint] = [:]
        for ch in Set(phrase) {
            let k = key(ch == " " ? "␣" : String(ch))
            if k.exists { let r = k.frame; centers[ch] = CGPoint(x: r.midX, y: r.midY) }
        }
        let before = text(f)
        let rec = XCSynthesizedEventRecord(name: "typing", interfaceOrientation: .portrait)!
        for (i, ch) in phrase.enumerated() {
            guard var p = centers[ch] else { continue }
            // fingers never hit the exact centre twice
            p.x += CGFloat.random(in: -4...4); p.y += CGFloat.random(in: -4...4)
            let path = XCPointerEventPath(forTouchAt: p, offset: Double(i) * every)!
            path.liftUp(atOffset: Double(i) * every + hold)
            rec.add(path)
        }
        try? rec.synthesize()
        sleep(2)
        let after = text(f)
        return after.hasPrefix(before) ? String(after.dropFirst(before.count)) : after
    }

    /// Letters missing in `got` compared with `want` (lower case, in order).
    private func lost(_ want: String, _ got: String) -> Int {
        let a = Array(want.lowercased()), b = Array(got.lowercased())
        var d = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { for j in 0...b.count {
            if i == 0 || j == 0 { d[i][j] = 0 } else { d[i][j] = a[i - 1] == b[j - 1] ? d[i - 1][j - 1] + 1 : max(d[i - 1][j], d[i][j - 1]) }
        } }
        return a.count - d[a.count][b.count]
    }

    /// A phrase at human speeds, with and without two thumbs overlapping.
    func test4_fastPhrase() {
        let f = field()
        f.tap()
        sleep(1)
        let phrase = "привет как дела у тебя все хорошо давай встретимся в субботу утром "
        var total = 0, missing = 0
        for (every, hold) in [(0.20, 0.08), (0.15, 0.08), (0.12, 0.09), (0.10, 0.12), (0.08, 0.12)] {
            let got = typeFast(phrase, every: every, hold: hold, f)
            let l = lost(phrase, got)
            total += phrase.count; missing += l
            print("ROBOT \(Int(1 / every))/s hold \(Int(hold * 1000))ms: lost \(l) of \(phrase.count) «\(got)»")
        }
        print("ROBOT phrase total: lost \(missing) of \(total)")
    }

    /// Like a person: uneven rhythm (0.12–0.45 s), uneven press (0.05–0.2 s), sometimes two thumbs overlap.
    func test5_humanLike() {
        let f = field()
        f.tap()
        sleep(1)
        ensureRussian()
        let phrases = ["как дела ты смотрел новый телевизор ", "что думаешь оно того стоит или подождать ",
                       "давай обсудим модели и цены завтра ", "мне нужно подумать до субботы "]
        var total = 0, missing = 0
        for (n, phrase) in phrases.enumerated() {
            var centers: [Character: CGPoint] = [:]
            for ch in Set(phrase) {
                let k = key(ch == " " ? "␣" : String(ch))
                if k.exists { let r = k.frame; centers[ch] = CGPoint(x: r.midX, y: r.midY) }
            }
            let before = text(f)
            let rec = XCSynthesizedEventRecord(name: "human \(n)", interfaceOrientation: .portrait)!
            var t = 0.0
            for ch in phrase {
                guard var p = centers[ch] else { continue }
                p.x += CGFloat.random(in: -6...6); p.y += CGFloat.random(in: -6...6)
                let path = XCPointerEventPath(forTouchAt: p, offset: t)!
                path.liftUp(atOffset: t + Double.random(in: 0.05...0.2))
                rec.add(path)
                t += Double.random(in: 0.12...0.45)
            }
            try? rec.synthesize()
            sleep(2)
            let after = text(f)
            let got = after.hasPrefix(before) ? String(after.dropFirst(before.count)) : after
            let l = lost(phrase, got)
            total += phrase.count; missing += l
            print("ROBOT human \(n): lost \(l) of \(phrase.count) «\(got)»")
        }
        print("ROBOT human total: lost \(missing) of \(total)")
    }

    /// A real swipe along the space bar still switches the language (and back).
    func test6_spaceSwipe() {
        let f = field()
        f.tap()
        sleep(1)
        ensureRussian()
        let sp = key("␣")
        // a quick flick: short press, fast drag
        let swipe = { sp.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.01, thenDragTo: sp.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0) }
        swipe(); sleep(1)
        let en = key("q").exists
        swipe(); sleep(1)
        let ru = key("й").exists
        print("ROBOT swipe: to EN \(en ? "ok" : "FAILED"), back to RU \(ru ? "ok" : "FAILED"), text «\(text(f))»")
    }

    /// Words with pauses (thinking between words), like real chat typing: the first key after a pause must work.
    func test7_pauses() {
        let f = field()
        f.tap()
        sleep(1)
        ensureRussian()
        let phrase = "я проверяю как печатает клавиатура после паузы и пробела "
        var centers: [Character: CGPoint] = [:]
        for ch in Set(phrase) {
            let k = key(ch == " " ? "␣" : String(ch))
            if k.exists { let r = k.frame; centers[ch] = CGPoint(x: r.midX, y: r.midY) }
        }
        let before = text(f)
        let rec = XCSynthesizedEventRecord(name: "pauses", interfaceOrientation: .portrait)!
        var t = 0.0
        for ch in phrase {
            guard let p = centers[ch] else { continue }
            let path = XCPointerEventPath(forTouchAt: p, offset: t)!
            path.liftUp(atOffset: t + 0.08)
            rec.add(path)
            t += ch == " " ? Double.random(in: 0.6...1.5) : 0.18      // a pause after each word
        }
        try? rec.synthesize()
        sleep(2)
        let after = text(f)
        let got = after.hasPrefix(before) ? String(after.dropFirst(before.count)) : after
        print("ROBOT pauses: lost \(lost(phrase, got)) of \(phrase.count) «\(got)»")
    }

    /// A typo left behind, more words typed, then the "↩ fix" button fixes it in place.
    func test8_previousWordButton() {
        let f = field()
        f.tap()
        sleep(1)
        ensureRussian()
        _ = typeFast("я работл весь день ", every: 0.25, hold: 0.08, f)
        sleep(1)
        let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "↩")).firstMatch
        let seen = chip.waitForExistence(timeout: 2)
        print("ROBOT chip: \(seen ? chip.label : "none"), text before «\(text(f))»")
        if seen { chip.tap(); sleep(1) }
        print("ROBOT chip: text after «\(text(f))»")
    }

    /// The keyboard learns what the user writes next: after "доброе утро" twice, "доброе " suggests "утро".
    func test9_learnsNextWord() {
        let f = field()
        f.tap()
        sleep(1)
        ensureRussian()
        _ = typeFast("доброе утро всем. доброе утро всем. доброе ", every: 0.2, hold: 0.08, f)
        sleep(1)
        let shown = ((try? app.snapshot())?.dictionaryRepresentation).map { d -> [String] in
            func labels(_ d: [XCUIElement.AttributeName: Any]) -> [String] {
                let own = (d[.elementType] as? UInt) == XCUIElement.ElementType.button.rawValue ? [d[.label] as? String ?? ""] : []
                return own + ((d[.children] as? [[XCUIElement.AttributeName: Any]]) ?? []).flatMap(labels)
            }
            return labels(d).filter { !$0.isEmpty }
        } ?? []
        print("ROBOT next: bar «\(shown.joined(separator: " | "))», text «\(text(f))»")
        let ph = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "утро")).firstMatch
        if ph.exists { ph.tap(); sleep(1) }
        print("ROBOT next: after tap «\(text(f))»")
    }

    private var centers: [Character: CGPoint] = [:]

    /// Types a script in one recording: letters and spaces as keys; "⏸" waits 0.8 s, "₁₂₃₄" are double spaces of
    /// different speed (hold, gap). Returns the whole text of the field.
    private func play(_ script: String, _ f: XCUIElement, every: Double = 0.11) -> String {
        let pairs: [Character: (Double, Double)] = ["₁": (0.05, 0.10), "₂": (0.08, 0.22), "₃": (0.12, 0.5), "₄": (0.10, 0.08)]
        for ch in Set(script) where centers[ch] == nil && ch != "⏸" && pairs[ch] == nil {
            let k = key(ch == " " ? "␣" : String(ch))
            if k.exists { let r = k.frame; centers[ch] = CGPoint(x: r.midX, y: r.midY) } else { print("ROBOT no key «\(ch)»") }
        }
        if centers[" "] == nil { let r = key("␣").frame; centers[" "] = CGPoint(x: r.midX, y: r.midY) }
        let rec = XCSynthesizedEventRecord(name: "script", interfaceOrientation: .portrait)!
        var t = 0.0
        func tap(_ p: CGPoint, _ at: Double, _ hold: Double) {
            let path = XCPointerEventPath(forTouchAt: p, offset: at)!
            path.liftUp(atOffset: at + hold)
            rec.add(path)
        }
        for ch in script {
            if ch == "⏸" { t += 0.8; continue }
            if let (hold, gap) = pairs[ch], let sp = centers[" "] {
                t += 0.15                                    // the thumb gets to the space bar
                tap(sp, t, hold); tap(CGPoint(x: sp.x + 6, y: sp.y), t + gap, hold)
                t += gap + hold + 0.7
                continue
            }
            guard let p = centers[ch] else { continue }
            tap(p, t, 0.07)
            t += every
        }
        try? rec.synthesize()
        sleep(1)
        return text(f)
    }

    /// Two quick spaces end the sentence, at any speed of the two taps and after any kind of word.
    func testA_doubleSpace() {
        let f = field()
        ensureRussian()
        for phrase in ["не надо коммерческих", "где ты", "я работл", "привет"] {
            var s = ""
            for g in "₁₂₃₄" { s += phrase + String(g) }
            let before = text(f)
            print("ROBOT dspace «\(phrase)»: «\(play(s, f).dropFirst(before.count))»")
        }
    }

    /// The main functions by typing alone: what goes in and what must come out.
    func testB_functions() {
        let f = field()
        ensureRussian()
        var bad = 0
        let cases: [(name: String, script: String, want: String)] = [
            ("double letters, fast", "коммерческих ванна длинный ", "оммерческих ванна длинный "),
            ("typo fixed on space", "првиет ", "ривет "),
            ("typo, neighbour key", "хорощо ", "орошо "),
            ("typo, two quick spaces", "првиет₂", "ривет! "),
            ("typo, two quick spaces 2", "хорощо₂", "орошо. "),
            ("typo mid-sentence", "это хорощо ", "то хорошо "),
            ("a typo is never learned", "хорощо хорощо хорощо хорощо ", "орошо хорошо хорошо хорошо "),
            ("question", "когда ты придешь₂", "огда ты придешь? "),
            ("greeting with a name", "привет саша₂", "! "),
            ("real words stay", "вот так и живем₂", "от так и живем. "),
            ("capital after the end", "да₂нет₂", "Нет. "),
            ("three spaces", "дом₂ ", "ом.  "),
            ("shortcut stays as typed", "кд ", "д "),
        ]
        for c in cases {
            let before = text(f)
            let got = String(play(c.script + "⏸", f, every: 0.13).dropFirst(before.count))
            let ok = got.hasSuffix(c.want)
            if !ok { bad += 1 }
            print("ROBOT func \(ok ? "ok" : "FAILED") \(c.name): «\(c.script)» → «\(got)»")
            _ = play("₂", f)
        }
        print("ROBOT func: \(cases.count - bad) of \(cases.count) ok")
    }

    /// The next word in the right case: genitive without a preposition, "-ах/-ях" after "в / на / о".
    func testC_nextWordCase() {
        let f = field()
        ensureRussian()
        for (script, want) in [("не надо коммерческих ", "целей"), ("в коммерческих ", "целях"), ("много закрытых ", "дверей"),
                               ("в идеальных ", "условиях"), ("нет идеальных ", "условий")] {
            _ = play(script + "⏸", f)
            let b = app.buttons[want].firstMatch
            print("ROBOT case \(b.exists ? "ok" : "FAILED") «\(script)» → «\(want)»")
            _ = play("₂", f)
        }
    }

    /// A typo is fixed by itself at a space, a mark and a new line; ⌫ right after brings the typed word back with its mark.
    func testE_autocorrect() {
        let f = field()
        ensureRussian()
        var bad = 0, all = 0
        func check(_ name: String, _ want: String, _ got: String) {
            all += 1
            if got.lowercased() != want { bad += 1 }
            print("ROBOT fix \(got.lowercased() == want ? "ok" : "FAILED") \(name): «\(got)» want «\(want)»")
        }
        func run(_ script: String) -> String { let b = text(f); return String(play(script + "⏸", f, every: 0.13).dropFirst(b.count)) }
        func added(_ from: String) -> String { usleep(500_000); return String(text(f).dropFirst(from.count)) }
        check("space", "сообщение ", run("сообщнеие "))
        check("two slips", "клавиатура ", run("клаиватцра "))
        check("full stop and space", "хорошо. ", run("хороошо. "))
for _ in 0..<3 { check("a full stop inside", "ввв.хороошо.ком ", run("ввв.хороошо.ком ")) }
        // the question mark: a long press on the full stop
        var b = text(f)
        _ = run("сегодян")
        key(".").press(forDuration: 0.9)
        var t = added(b)
        check("mark by a long press", "сегодня" + t.suffix(1), t)
        key("⌫").tap()
        t = added(b)
        check("⌫ brings the word back, the mark stays", "сегодян" + t.suffix(1), t)
        check("then it is left alone", " сегодян ", run(" сегодян "))
        // a new line
        b = text(f)
        _ = run("рабоатет")
        key("⏎").tap()
        check("new line", "работает\n", added(b))
        // ⌫ after the space
        b = text(f)
        _ = run("скорсоть ")
        key("⌫").tap()
        check("⌫ after a space", "скорсоть", added(b))
        // nothing indecent comes up by itself, a right word gets no "↩" button
        _ = run(" она⏸")
        func shown(_ start: String) -> String { "\(app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", start)).count)" }
        check("no indecent suggestions", "0", shown("онан"))
        _ = run(" опечатки ")
        check("no button for a right word", "0", shown("↩"))
        // the keyboard goes away and comes back with all its keys
        XCUIDevice.shared.press(.home); sleep(2); app.activate(); sleep(2)
        if !key("␣").exists { f.tap(); sleep(2) }
        centers = [:]
        check("typing after a return to the app", "привет ", run("привет "))
        print("ROBOT fix: \(all - bad) of \(all) ok")
    }

    /// The other functions: number pad, calculator, long press, emoji, addresses, English, undo, settings.
    func testD_more() {
        let f = field()
        ensureRussian()
        var bad = 0, all = 0
        func check(_ name: String, _ ok: Bool, _ got: String) {
            all += 1
            if !ok { bad += 1 }
            print("ROBOT more \(ok ? "ok" : "FAILED") \(name): «\(got)»")
        }
        func run(_ script: String) -> String { let b = text(f); return String(play(script + "⏸", f, every: 0.13).dropFirst(b.count)) }
        func page(_ k: String) { key(k).tap(); usleep(400_000); centers = [:] }

        // ⌫ right after a fix brings the typed word back, and it is then left alone
        _ = run("првиет ")
        key("⌫").tap(); usleep(400_000)
        var t = text(f)
        check("undo a fix with ⌫", t.lowercased().hasSuffix("првиет"), String(t.suffix(12)))
        _ = run("₂")

        // long press: е → ё
        key("е").press(forDuration: 0.9); usleep(400_000)
        t = text(f)
        check("long press е → ё", t.lowercased().hasSuffix("ё"), String(t.suffix(4)))
        _ = run("₂")

        page("numbers")
        t = run("200+15%=")
        check("calculator 200+15%=", t.hasSuffix("=230"), t)
        t = run(" 5'5\"=")
        check("number pad signs", t.hasPrefix(" 5'5\"="), t)
        page("numbers")          // the lit key brings the letters back
        t = run(" 33 ")
        check("digits on the letters page", t == " 33 ", t)

        // "#+=", "123" and the emoji key never move, the one that is on is marked
        func places() -> String { ["symbols", "numbers", "emoji", "⏎"].map { n in let r = key(n).frame; return "\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))" }.joined(separator: " ") }
        func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/exokey-page-\(n).png")) }
        let home = places(); shot("letters")
        for n in ["symbols", "numbers", "emoji"] {
            key(n).tap(); sleep(1); shot(n)
            check("keys in place on \(n)", places() == home && key(n).isSelected, "\(home) | \(places())")
        }
        key("numbers").tap(); usleep(500_000)
        check("from emoji to numbers", key("numbers").isSelected && !key("emoji").isSelected && key("°").exists, "")
        key("numbers").tap(); usleep(500_000)
        check("letters again", key("й").exists && !key("numbers").isSelected, "")

        key("emoji").tap(); sleep(1)
        // the first emoji of the panel by its place: above "return", in the first full column (the recent ones before it may be few)
        let was = text(f)
        let ret = key("⏎").frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 90, dy: ret.minY - ret.height * 2.5)).tap()
        usleep(500_000)
        print("ROBOT emoji: «\(text(f).suffix(4))»")
        let emojiShown = text(f) != was
        t = text(f)
        check("emoji panel", emojiShown && t.unicodeScalars.last.map { $0.properties.isEmoji && !$0.isASCII } == true, String(t.suffix(3)))
        key("emoji").tap(); usleep(500_000)
        check("back from emoji", key("й").exists, "")
        // the text decides what comes first
        _ = run(" поздравляю с днем рождения")
        key("emoji").tap(); sleep(1); shot("fit")
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 26, dy: app.buttons["emojiSearch"].frame.maxY + 25)).tap(); usleep(500_000)
        check("emoji for the text come first", "🎂🎉🥳🎁".contains(text(f).last ?? " "), String(text(f).suffix(3)))
        // the search field is always there; the query is typed with the letters
        app.buttons["emojiSearch"].tap(); sleep(1); centers = [:]
        let typedSoFar = text(f)
        for c in ["к", "о", "т"] { key(c).tap() }
        usleep(500_000); shot("search")
        check("the query stays out of the text", text(f) == typedSoFar, String(text(f).suffix(5)))
        app.buttons["🐱"].firstMatch.tap(); sleep(1)
        check("search kot", text(f).hasSuffix("🐱"), String(text(f).suffix(3)))
        check("letters after the search", key("1").exists && key("й").exists && !app.buttons["emojiSearch"].exists, "")

        // English by a swipe on the space bar
        let sp = key("␣")
        sp.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.01, thenDragTo: sp.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0)
        sleep(1); centers = [:]
        check("swipe to English", key("q").exists, "")
        t = run(" teh ")
        check("English typo teh", t.lowercased().hasSuffix("the "), t)
        t = run("www.cnn.com₂")
        check("a link and two spaces", t.hasSuffix("www.cnn.com  "), t)
        t = run("192.168.5.44₂")
        check("an IP address and two spaces", t.hasSuffix("192.168.5.44  "), t)
        t = run("where are you₂")
        check("English question", t.hasSuffix("here are you? "), t)

        let gear = app.buttons["Gear shape"].firstMatch
        if gear.exists { gear.tap(); sleep(1) }
        check("settings open", !key("q").exists || app.switches.count > 0, "\(app.switches.count) switches")
        settings(check)
        print("ROBOT more: \(all - bad) of \(all) ok")
    }

    /// Spanish: downloaded in the app (from a file on the Mac: EXO_LANGUAGES), then typed with.
    func testG_spanish() {
        var bad = 0, all = 0
        func check(_ name: String, _ ok: Bool, _ got: String) { all += 1; if !ok { bad += 1 }; print("ROBOT es \(ok ? "ok" : "FAILED") \(name): «\(got)»") }
        app.terminate()
        app.launchEnvironment["EXO_LANGUAGES"] = "file:///Users/yanoheka/exokey/build/languages/"
        app.launch()
        let get = app.buttons["download-es"].firstMatch, toggle = app.switches["Español"].firstMatch
        for _ in 0..<8 where !(get.exists && get.isHittable) && !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        check("offered for download", get.exists, get.exists ? get.label : "-")
        if get.exists { get.tap() }
        check("downloaded and on", toggle.waitForExistence(timeout: 15) && toggle.value as? String == "1", "")
        let f = field()
        for _ in 0..<5 where !key("ñ").exists {
            let sp = key("␣")
            sp.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.01, thenDragTo: sp.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0)
            sleep(1)
        }
        check("the layout has ñ", key("ñ").exists, "")
        centers = [:]
        func run(_ script: String) -> String { let b = text(f); return String(play(script + "⏸", f, every: 0.13).dropFirst(b.count)) }
        for (typed, want) in [("rapido ", "rápido "), ("la cancion ", "la canción "), ("manana ", "mañana "), ("gracais ", "gracias "), ("esta ", "esta "), ("los niños ", "los niños ")] {
            let t = run(typed)
            check(typed, t.lowercased() == want, t)
        }
        _ = run("₂")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/exokey-es.png"))
        let t = run("dónde estas₂".replacingOccurrences(of: "ó", with: "o"))
        check("typed without marks", t.lowercased().hasPrefix("dónde") || t.lowercased().hasPrefix("donde"), t)
        key(".").press(forDuration: 0.9)
        print("ROBOT es: \(all - bad) of \(all) ok")
    }

    func testH_portuguese() {
        downloaded("pt", "Português", [("nao ", "não "), ("voce ", "você "), ("a cancao ", "a canção "), ("obrigaod ", "obrigado "), ("amanha ", "amanhã "),
                                       ("o carro  ", "o carro. "), ("onde esta  ", "onde esta? "), ("bom dia  ", "bom dia! ")])
    }

    func testI_french() {
        downloaded("fr", "Français", [("francais ", "français "), ("cest ", "c'est "), ("l'hommme ", "l'homme "), ("l'homme ", "l'homme "), ("ma soeur ", "ma sœur "),
                                      ("ca ", "ça "), ("la voiture  ", "la voiture. "), ("merci  ", "merci\u{A0}! "), ("comment ça va  ", "comment ça va\u{A0}? ")])
    }

    /// A language downloaded in the app (from build/languages on the Mac), then typed with.
    private func downloaded(_ id: String, _ title: String, _ words: [(String, String)]) {
        var bad = 0, all = 0
        func check(_ name: String, _ ok: Bool, _ got: String) { all += 1; if !ok { bad += 1 }; print("ROBOT \(id) \(ok ? "ok" : "FAILED") \(name): «\(got)»") }
        app.terminate()
        app.launchEnvironment["EXO_LANGUAGES"] = "file:///Users/yanoheka/exokey/build/languages/"
        app.launch()
        let get = app.buttons["download-\(id)"].firstMatch, toggle = app.switches[title].firstMatch
        for _ in 0..<8 where !(get.exists && get.isHittable) && !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        check("offered for download", get.exists, get.exists ? get.label : "-")
        if get.exists { get.tap() }
        check("downloaded and on", toggle.waitForExistence(timeout: 15) && toggle.value as? String == "1", "")
        let f = field()
        func run(_ script: String) -> String { let b = text(f); return String(play(script + "⏸", f, every: 0.13).dropFirst(b.count)) }
        var there = false
        for _ in 0..<7 where !there {
            centers = [:]
            there = id == "fr" ? key("a").exists && key("a").frame.minY < key("q").frame.minY : key("q").exists && run("nao ").lowercased() == "não "
            if there { break }
            let sp = key("␣")
            sp.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.01, thenDragTo: sp.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)), withVelocity: .fast, thenHoldForDuration: 0)
            sleep(1)
        }
        check("the layout is on", there, "")
        centers = [:]
        for (typed, want) in words {
            // "ç" is on a long press: typed as "c" here
            let t = run(typed.replacingOccurrences(of: "ç", with: "c").replacingOccurrences(of: "ù", with: "u"))
            check(typed, t.lowercased() == want, t)
        }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/exokey-\(id).png"))
        print("ROBOT \(id): \(all - bad) of \(all) ok")
    }

    /// The settings alone (quick).
    func testF_settings() {
        let f = field()
        f.tap(); sleep(1)
        app.buttons["Gear shape"].firstMatch.tap(); sleep(1)
        settings { n, ok, got in print("ROBOT settings \(ok ? "ok" : "FAILED") \(n): «\(got)»") }
    }

    /// ✕ brings the old value back, "Save" keeps the new one; the version is shown.
    private func settings(_ check: (String, Bool, String) -> Void) {
        let app = XCUIApplication()
        func button(_ names: [String]) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch }
        let sw = app.switches.matching(NSPredicate(format: "label IN %@", ["Калькулятор", "Calculator"])).firstMatch
        func value() -> String { sw.value as? String ?? "?" }
        func reopen() { let g = app.buttons["Gear shape"].firstMatch; if g.waitForExistence(timeout: 3) { g.tap(); sleep(1) } }
        func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/exokey-settings-\(n).png")) }
        shot("top")
        let old = value()
        sw.tap(); let changed = value()
        button(["Отмена", "Скасувати", "Cancel"]).tap(); sleep(1)
        check("keys back after ✕", key("␣").exists, "")
        reopen()
        check("✕ drops the change", changed != old && value() == old, "\(old) \(changed) \(value())")
        sw.tap(); button(["Сохранить", "Зберегти", "Save"]).tap(); sleep(1); reopen()
        check("Save keeps the change", value() == changed, value())
        sw.tap()
        check("version shown", app.staticTexts["version"].exists, app.staticTexts["version"].label)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        for n in ["2", "3"] { from.press(forDuration: 0.05, thenDragTo: to); sleep(1); shot(n) }
        button(["Сохранить", "Зберегти", "Save"]).tap(); sleep(1)
        check("keys back after Save", key("␣").exists, "")
    }

    /// Simulator: turns ExoKey on in Settings → General → Keyboard → Keyboards (as a user does), if it is off.
    func test00_enableKeyboard() {
        let st = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        st.terminate(); st.launch()
        func open(_ name: String) -> Bool {
            let e = st.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            for _ in 0..<6 where !(e.exists && e.isHittable) { st.swipeUp() }
            guard e.exists else { print("ROBOT settings: no «\(name)»: \(st.buttons.allElementsBoundByIndex.map(\.label).prefix(40))"); return false }
            e.tap(); sleep(1)
            return true
        }
        guard open("General"), open("Keyboard"), open("Keyboards,") else { return }
        if st.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'ExoKey'")).firstMatch.exists { print("ROBOT settings: ExoKey listed already") }
        else if open("Add New Keyboard"), st.staticTexts["ExoKey"].waitForExistence(timeout: 3) {
            st.staticTexts["ExoKey"].tap(); sleep(1); print("ROBOT settings: ExoKey added") }
        print("ROBOT settings: \(st.buttons.allElementsBoundByIndex.map(\.label).prefix(30)) \(st.staticTexts.allElementsBoundByIndex.map(\.label).prefix(30))")
    }
}
