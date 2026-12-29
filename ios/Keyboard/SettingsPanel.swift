import UIKit

/// Settings inside the keyboard, almost the whole screen high. ✕ brings back what was there before, "Save" keeps the changes.
final class SettingsPanel: UIView {
    var onClose: (() -> Void)?
    var onTapTest: (() -> Void)?
    var onButtonTest: (() -> Void)?

    private let d = KLog.defaults
    private static let keys = ["langs", "genderMode", "autocorrect", "emojiKey", "translate", "contacts", "calculator", "haptics",
                               "hapticStrength2", "hapticShort", "animations", "log", "simple", "showTouches"]
    private let before: [String: Any]
    private let stack = UIStackView()

    static let version: String = {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }()

    init(fullAccess: Bool, lang: KeyboardLang) {
        before = KLog.defaults.dictionaryRepresentation().filter { Self.keys.contains($0.key) }
        super.init(frame: .zero)
        backgroundColor = .systemGroupedBackground
        build(fullAccess: fullAccess, lang: lang)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// ✕, and the keyboard closing with the settings open.
    func cancel() {
        for k in Self.keys { if let v = before[k] { d.set(v, forKey: k) } else { d.removeObject(forKey: k) } }
    }

    // MARK: content

    private func build(fullAccess: Bool, lang: KeyboardLang) {
        stack.axis = .vertical
        stack.spacing = 6

        section(tr("Языки", "Мови", "Languages"))
        card(KeyboardLang.allCases.map { l in
            guard l.installed else {
                let h = UIStackView(arrangedSubviews: [label(l.title), label(tr("скачать в приложении", "завантажити в застосунку", "download in the app"), 14, .secondaryLabel)])
                h.distribution = .equalSpacing
                return h
            }
            return row(l.title, on: KeyboardLang.enabled.contains(l)) { [d] on in
                var s = Set(KeyboardLang.enabled.map(\.rawValue))
                if on { s.insert(l.rawValue) } else { s.remove(l.rawValue) }
                if s.isEmpty { s.insert(l.rawValue) }
                d.set(Array(s), forKey: "langs")
            }
        }, tr("Свайп по пробелу переключает включённые языки. Новые языки скачиваются в приложении ExoKey.", "Свайп по пробілу перемикає увімкнені мови. Нові мови завантажуються в застосунку ExoKey.", "Swipe the space bar to change the language. New languages are downloaded in the ExoKey app."))

        section(tr("Набор текста", "Набір тексту", "Typing"))
        card([toggle(tr("Автозамена опечаток", "Автозаміна помилок", "Fix typos"), "autocorrect")],
             tr("⌫ сразу после замены возвращает ваше слово.", "⌫ одразу після заміни повертає ваше слово.", "⌫ right after a fix brings your word back."))
        card([toggle(tr("Калькулятор", "Калькулятор", "Calculator"), "calculator")],
             tr("Наберите 2+2= — ответ появится сам.", "Наберіть 2+2= — відповідь з'явиться сама.", "Type 2+2= and the answer appears."))
        card([toggle(tr("Имена и e-mail из контактов", "Імена та e-mail з контактів", "Names and e-mail from contacts"), "contacts")],
             tr("Контакты подключаются в приложении ExoKey.", "Контакти підключаються в застосунку ExoKey.", "Connect your contacts in the ExoKey app."))
        card([toggle(tr("Перевод над подсказками", "Переклад над підказками", "Translation above the suggestions"), "translate", false)],
             tr("Нажатие на строку заменяет абзац переводом. Языки перевода скачиваются в приложении ExoKey.", "Натискання на рядок замінює абзац перекладом. Мови перекладу завантажуються в застосунку ExoKey.", "Tap the line to replace the paragraph. Download the translation languages in the ExoKey app."))
        if KeyboardLang.enabled.contains(.ru) { genderCard() }

        section(tr("Клавиши", "Клавіші", "Keys"))
        card([toggle(tr("Кнопка эмодзи", "Кнопка емодзі", "Emoji key"), "emojiKey", Layouts.emojiKey)], nil)
        card([toggle(tr("Показывать нажатую букву", "Показувати натиснуту літеру", "Show the pressed letter"), "animations", KeyboardView.animations)],
             tr("Буква всплывает над пальцем, а клавиша меняет цвет.", "Літера з'являється над пальцем, а клавіша змінює колір.", "The letter pops up above your finger and the key changes colour."))
        let strength = UISegmentedControl(items: [tr("слабая", "слабка", "light"), tr("средняя", "середня", "medium"), tr("сильная", "сильна", "strong")])
        strength.selectedSegmentIndex = d.object(forKey: "hapticStrength2") as? Int ?? 0
        strength.addAction(UIAction { [d] _ in d.set(strength.selectedSegmentIndex, forKey: "hapticStrength2") }, for: .valueChanged)
        card([toggle(tr("Вибрация", "Вібрація", "Vibration"), "haptics"), strength, toggle(tr("Короткая, чёткая", "Коротка, чітка", "Short and crisp"), "hapticShort")],
             fullAccess ? nil : tr("Нужен полный доступ: Настройки → Основные → Клавиатура → Клавиатуры → ExoKey.", "Потрібен повний доступ: Параметри → Загальні → Клавіатура → Клавіатури → ExoKey.", "Needs Full Access: Settings → General → Keyboard → Keyboards → ExoKey."))

        statistics(lang)
        if KLog.dev { debug() }

        let v = label(tr("Версия", "Версія", "Version") + " " + Self.version, 13, .secondaryLabel)
        v.textAlignment = .center
        v.accessibilityIdentifier = "version"
        stack.addArrangedSubview(v)
        layout()
    }

    private func genderCard() {
        let seg = UISegmentedControl(items: [tr("авто", "авто", "auto"), "пошёл", "пошла", tr("выкл.", "вимк.", "off")])
        let order = ["auto", "masculine", "feminine", "none"]
        seg.selectedSegmentIndex = order.firstIndex(of: KeyboardView.genderMode) ?? 0
        seg.addAction(UIAction { [d] _ in d.set(order[seg.selectedSegmentIndex], forKey: "genderMode") }, for: .valueChanged)
        let now = [Gender.masculine: "пошёл", .feminine: "пошла"][KeyboardView.gender] ?? tr("пока не ясно", "поки не ясно", "not clear yet")
        card([label(tr("Подсказки о себе", "Підказки про себе", "Forms about myself (Russian)")), seg],
             tr("Авто — по тому, как вы пишете. Сейчас: ", "Авто — за тим, як ви пишете. Зараз: ", "Auto: from your typing. Now: ") + now + ".")
    }

    private func statistics(_ lang: KeyboardLang) {
        section(tr("Статистика", "Статистика", "Statistics"))
        let today = Stats.sum(1), week = Stats.sum(7), prev = Stats.sum(7, ago: 7), all = Stats.all
        let head = [tr("Сегодня", "Сьогодні", "Today"), tr("7 дней", "7 днів", "7 days"), tr("Всего", "Усього", "Total")]
        func line(_ name: String, _ f: (Stats.Day) -> String) -> UIView { columns([name] + [today, week, all].map(f)) }
        func share(_ d: Stats.Day) -> String { d.words < 10 ? "–" : String(format: "%.1f%%", Double(d.fixed - d.undone) / Double(d.words) * 100) }
        var rows = [
            columns([""] + head, .secondaryLabel),
            line(tr("Слова", "Слова", "Words")) { "\($0.words)" },
            line(tr("Слов в минуту", "Слів за хвилину", "Words a minute")) { $0.speed.map(String.init) ?? "–" },
            line(tr("Исправлено", "Виправлено", "Fixed")) { "\($0.fixed)" },
            line(tr("Возвращено ⌫", "Повернено ⌫", "Undone with ⌫")) { "\($0.undone)" },
            line(tr("Доля опечаток", "Частка помилок", "Share of typos"), share),
            line(tr("Стираний", "Стирань", "Erased")) { "\($0.erased)" },
        ]
        if let a = week.speed, let b = prev.speed {
            let diff = a - b
            rows.append(label(tr("Скорость к прошлой неделе: ", "Швидкість до минулого тижня: ", "Speed against the week before: ") + (diff > 0 ? "+" : "") + "\(diff)", 14, diff >= 0 ? .systemGreen : .systemOrange))
        }
        rows.append(HeatMap(lang))
        let reset = UIButton(type: .system)
        reset.setTitle(tr("Сбросить статистику", "Скинути статистику", "Reset statistics"), for: .normal)
        var sure = false
        reset.addAction(UIAction { [weak reset] _ in
            if sure { Stats.reset(); reset?.setTitle(tr("Сброшено", "Скинуто", "Done"), for: .normal); reset?.isEnabled = false; return }
            sure = true
            reset?.setTitle(tr("Точно сбросить? Вернуть нельзя", "Точно скинути? Повернути не можна", "Really reset? This can't be undone"), for: .normal)
            reset?.setTitleColor(.systemRed, for: .normal)
        }, for: .touchUpInside)
        rows.append(reset)
        card(rows, tr("Чем ярче клавиша, тем чаще вы её нажимаете. Хранятся только числа, без текста, и только на этом устройстве.", "Що яскравіша клавіша, то частіше ви її натискаєте. Зберігаються лише числа, без тексту, і лише на цьому пристрої.", "The brighter the key, the more often you press it. Only numbers are kept, no text, and only on this device."))
    }

    /// Tests and the log: only in builds made on the Mac.
    private func debug() {
        section(tr("Для отладки", "Для налагодження", "Debugging"))
        func button(_ t: String, _ f: @escaping () -> Void) -> UIView {
            let b = UIButton(type: .system)
            b.setTitle(t, for: .normal)
            b.contentHorizontalAlignment = .leading
            b.addAction(UIAction { _ in f() }, for: .touchUpInside)
            return b
        }
        card([toggle(tr("Журнал для отладки", "Журнал для налагодження", "Debug log"), "log"), toggle(tr("Простой режим", "Простий режим", "Simple mode"), "simple", false), toggle(tr("Показывать касания", "Показувати дотики", "Show touches"), "showTouches", false),
              button(tr("Тест: системные кнопки", "Тест: системні кнопки", "Test: system buttons")) { [weak self] in self?.onButtonTest?() },
              button(tr("Тест касаний", "Тест дотиків", "Touch test")) { [weak self] in self?.onTapTest?() }], nil)
    }

    // MARK: pieces

    private func layout() {
        // always dark, in both themes: it shows where the app ends and the settings begin
        let bar = UIView()
        bar.backgroundColor = UIColor(red: 0.13, green: 0.14, blue: 0.17, alpha: 1)
        let title = label(tr("Настройки ExoKey", "Налаштування ExoKey", "ExoKey settings"), 17, .white)
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.textAlignment = .center
        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)), for: .normal)
        close.tintColor = .white
        close.accessibilityLabel = tr("Отмена", "Скасувати", "Cancel")
        close.addAction(UIAction { [weak self] _ in self?.cancel(); self?.onClose?() }, for: .touchUpInside)
        let save = UIButton(type: .system)
        save.setTitle(tr("Сохранить", "Зберегти", "Save"), for: .normal)
        save.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        save.tintColor = .systemOrange
        save.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        let scroll = UIScrollView()
        scroll.alwaysBounceVertical = true
        if #available(iOS 26.0, *) { scroll.topEdgeEffect.isHidden = true }   // iOS blurred the first line under the edge
        for v in [scroll, bar] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        for v in [title, close, save] { v.translatesAutoresizingMaskIntoConstraints = false; bar.addSubview(v) }
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        let c = scroll.contentLayoutGuide
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: topAnchor), bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor), bar.heightAnchor.constraint(equalToConstant: 52),
            title.centerXAnchor.constraint(equalTo: bar.centerXAnchor), title.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            close.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 4), close.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            close.widthAnchor.constraint(equalToConstant: 48), close.heightAnchor.constraint(equalToConstant: 48),
            save.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -16), save.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            save.heightAnchor.constraint(equalToConstant: 48),
            scroll.topAnchor.constraint(equalTo: bar.bottomAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor), scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: c.topAnchor, constant: 14), stack.bottomAnchor.constraint(equalTo: c.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 16), stack.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32),
        ])
    }

    private func label(_ s: String, _ size: CGFloat = 16, _ color: UIColor = .label) -> UILabel {
        let l = UILabel()
        l.text = s
        l.font = .systemFont(ofSize: size)
        l.textColor = color
        l.numberOfLines = 0
        return l
    }

    private func section(_ s: String) {
        let l = label(s, 20)
        l.font = .systemFont(ofSize: 20, weight: .bold)
        if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(22, after: last) }
        stack.addArrangedSubview(l)
    }

    /// A white card with rows, and a grey explanation under it.
    private func card(_ rows: [UIView], _ note: String?) {
        let v = UIStackView(arrangedSubviews: rows)
        v.axis = .vertical
        v.spacing = 10
        v.isLayoutMarginsRelativeArrangement = true
        v.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
        v.backgroundColor = .secondarySystemGroupedBackground
        v.layer.cornerRadius = 12
        stack.addArrangedSubview(v)
        var last: UIView = v
        if let note {
            let n = label(note, 13, .secondaryLabel)
            stack.addArrangedSubview(n)
            last = n
        }
        stack.setCustomSpacing(14, after: last)
    }

    private func toggle(_ title: String, _ key: String, _ standard: Bool = true) -> UIView {
        row(title, on: d.object(forKey: key) as? Bool ?? standard) { [d] in d.set($0, forKey: key) }
    }

    private func row(_ title: String, on: Bool, _ changed: @escaping (Bool) -> Void) -> UIView {
        let sw = UISwitch()
        sw.isOn = on
        sw.accessibilityLabel = title
        sw.addAction(UIAction { _ in changed(sw.isOn) }, for: .valueChanged)
        sw.setContentCompressionResistancePriority(.required, for: .horizontal)
        sw.setContentHuggingPriority(.required, for: .horizontal)
        let h = UIStackView(arrangedSubviews: [label(title), sw])
        h.alignment = .center
        h.spacing = 8
        return h
    }

    private func columns(_ t: [String], _ color: UIColor = .label) -> UIView {
        let ls = t.enumerated().map { i, s in
            let l = label(s, i == 0 ? 15 : 14, color)
            if i > 0 { l.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular); l.textAlignment = .right }
            return l
        }
        let h = UIStackView(arrangedSubviews: ls)
        h.spacing = 6
        for l in ls.dropFirst() { l.widthAnchor.constraint(equalTo: h.widthAnchor, multiplier: 0.2).isActive = true }
        return h
    }
}
