import SwiftUI
import Contacts
import Translation

@main
struct ExoKeyMobileApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

/// Shared with the keyboard through the app group.
enum Shared {
    static let group = "group.com.jandiradmin.exokeymobile"
    static let defaults = UserDefaults(suiteName: group) ?? .standard
    static var contactsURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("contacts.json")
    }
}

struct ContentView: View {
    @State private var text = ""
    @State private var myEmails = Shared.defaults.string(forKey: "myEmails") ?? ""
    @State private var contactsStatus = ""
    @State private var abbreviations = Shared.defaults.string(forKey: "abbreviations") ?? Abbreviations.defaultText

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Включить клавиатуру", "Увімкнути клавіатуру", "Turn on the keyboard")) {
                    Text(tr("1. Настройки → Основные → Клавиатура → Клавиатуры", "1. Параметри → Загальні → Клавіатура → Клавіатури", "1. Settings → General → Keyboard → Keyboards"))
                    Text(tr("2. Новые клавиатуры → ExoKey. «Полный доступ» — по желанию: вибрация, контакты и курсы валют", "2. Нові клавіатури → ExoKey. «Повний доступ» — за бажанням: вібрація, контакти й курси валют", "2. Add New Keyboard → ExoKey. Full Access is optional: vibration, contacts and currency rates"))
                    Text(tr("3. Здесь в поле ниже: зажмите 🌐 и выберите ExoKey", "3. Тут, у полі нижче: утримуйте 🌐 і виберіть ExoKey", "3. In the field below: hold 🌐 and choose ExoKey"))
                    Button(tr("Открыть настройки", "Відкрити параметри", "Open Settings")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Section {
                    Button(tr("Подключить контакты", "Підключити контакти", "Connect contacts")) { loadContacts() }
                    if !contactsStatus.isEmpty { Text(contactsStatus).foregroundStyle(.secondary) }
                    TextField(tr("Мои e-mail (через запятую)", "Мої e-mail (через кому)", "My e-mails (comma-separated)"), text: $myEmails)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: myEmails) { _, v in Shared.defaults.set(v, forKey: "myEmails") }
                } header: {
                    Text(tr("Имена и e-mail", "Імена та e-mail", "Names and e-mail"))
                } footer: {
                    Text(tr("Имена и адреса остаются на iPhone. Клавиатура подсказывает адрес, когда набираете «имя@» или пишете в поле e-mail; «@Имя» — карточка контакта: что вставить (имя, телефон, e-mail, компания). После изменений в контактах нажмите «Подключить контакты» ещё раз.", "Імена та адреси залишаються на пристрої. Клавіатура підказує адресу, коли набираєте «ім'я@» або пишете в полі e-mail; «@Ім'я» — картка контакту: що вставити (ім'я, телефон, e-mail, компанія). Після змін у контактах натисніть «Підключити контакти» ще раз.", "Names and addresses stay on your device. The keyboard suggests an address when you type “name@” or write in an e-mail field; “@Name” opens the contact card: choose what to insert (name, phone, e-mail, company). After changing your contacts, tap “Connect contacts” again."))
                }
                Section {
                    TextEditor(text: $abbreviations)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 110)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onChange(of: abbreviations) { _, v in Shared.defaults.set(v, forKey: "abbreviations") }
                } header: {
                    Text(tr("Сокращения", "Скорочення", "Shortcuts"))
                } footer: {
                    Text(tr("Одно на строку: «те = т.е. | то есть». Пока набираете «те», варианты стоят в строке подсказок — нажмите нужный. Можно два слова: «и тд = и так далее». Клавиатура видит изменения, когда открывается заново.", "Одне на рядок: «тд = т. д. | так далі». Поки набираєте «тд», варіанти стоять у рядку підказок — натисніть потрібний. Можна два слова: «і тд = і так далі». Клавіатура бачить зміни, коли відкривається знову.", "One per line: “omw = on my way”, several variants with |. While you type the shortcut, the variants are in the suggestion bar: tap the one you need. Two words work too. The keyboard sees the changes when it opens again."))
                }
                LanguagesSection()
                TranslationSection()
                Section(tr("Проверка", "Перевірка", "Try it")) {
                    TextField(tr("Печатайте здесь", "Друкуйте тут", "Type here"), text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("testField")
                }
                Section(tr("Как пользоваться", "Як користуватися", "How to use")) {
                    Text(tr("Свайп по пробелу — EN ↔ RU", "Свайп по пробілу — інша мова", "Swipe the space bar to change the language"))
                    Text(tr("Долгое нажатие: е → ё, ь → ъ, цифры → символы, точка → ? , !", "Довге натискання: г → ґ, ь → апостроф, цифри → символи, крапка → ? , !", "Long press: digits → symbols and fractions, full stop → ? , !"))
                    Text(tr("Два пробела — точка. Двойное нажатие ⇧ — Caps Lock.", "Два пробіли — крапка. Подвійне натискання ⇧ — Caps Lock.", "Two spaces make a full stop. Double-tap ⇧ for Caps Lock."))
                    Text(tr("Калькулятор: 200+15%= → 230", "Калькулятор: 200+15%= → 230", "Calculator: 200+15%= → 230"))
                }
                Section(tr("О приложении", "Про застосунок", "About")) {
                    LabeledContent(tr("Версия", "Версія", "Version"),
                                   value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                    Link(tr("Оценить ExoKey в App Store", "Оцінити ExoKey в App Store", "Rate ExoKey in the App Store"), destination: ReviewRequest.writeURL)
                        .simultaneousGesture(TapGesture().onEnded { ReviewRequest.rated() })
                    Link(tr("Сайт exokey.top", "Сайт exokey.top", "Website: exokey.top"),
                         destination: URL(string: "https://exokey.top")!)
                    Link(tr("Политика конфиденциальности", "Політика конфіденційності", "Privacy policy"),
                         destination: URL(string: "https://exokey.top/ios/privacy/")!)
                    Link(tr("Поддержка и отзывы", "Підтримка та відгуки", "Support and feedback"),
                         destination: URL(string: "https://exokey.top/feedback/")!)
                    NavigationLink(tr("Лицензии", "Ліцензії", "Licenses")) { LicensesView() }
                }
            }
            .navigationTitle("ExoKey")
            .onAppear { refreshStatus() }
            .modifier(ReviewRequest())
        }
    }

    private func refreshStatus() {
        guard let url = Shared.contactsURL, let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([SharedContact].self, from: data) else { return }
        contactsStatus = tr("Контактов", "Контактів", "Contacts") + ": \(list.count), e-mail: \(list.reduce(0) { $0 + $1.e.count })"
    }

    private func loadContacts() {
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { ok, _ in
            guard ok else {
                DispatchQueue.main.async { contactsStatus = tr("Нет доступа: Настройки → ExoKey → Контакты", "Немає доступу: Параметри → ExoKey → Контакти", "No access: Settings → ExoKey → Contacts") }
                return
            }
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactEmailAddressesKey,
                        CNContactPhoneNumbersKey, CNContactOrganizationNameKey] as [CNKeyDescriptor]
            var list: [SharedContact] = []
            try? store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { c, _ in
                let name = [c.givenName, c.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                let emails = c.emailAddresses.map { String($0.value) }
                let phones = c.phoneNumbers.map { $0.value.stringValue }
                if !name.isEmpty || !emails.isEmpty || !c.organizationName.isEmpty {
                    list.append(SharedContact(n: name, k: c.nickname, e: emails, p: phones, o: c.organizationName))
                }
            }
            if let url = Shared.contactsURL, let data = try? JSONEncoder().encode(list) { try? data.write(to: url) }
            DispatchQueue.main.async { refreshStatus() }
        }
    }
}

struct SharedContact: Codable {
    let n: String      // name
    let k: String      // nickname
    let e: [String]    // e-mails
    var p: [String]? = nil   // phones
    var o: String? = nil     // company
}

/// Russian ↔ English for the translation line: the switch, and the download of the languages
/// (the keyboard can't show Apple's download sheet, the app can).
struct TranslationSection: View {
    @State private var on = Shared.defaults.bool(forKey: "translate")
    @State private var status = ""
    @State private var config: Any?

    var body: some View {
        Section {
            Toggle(tr("Перевод над подсказками", "Переклад над підказками", "Translation above the suggestions"), isOn: $on)
                .onChange(of: on) { _, v in Shared.defaults.set(v, forKey: "translate") }
            if #available(iOS 26.0, *) {
                Button(tr("Скачать языки для перевода", "Завантажити мови для перекладу", "Download translation languages")) { start() }
                    .modifier(Download(config: config as? TranslationSession.Configuration, status: $status, next: { start() }))
            } else {
                Text(tr("Нужна iOS 26 или новее", "Потрібна iOS 26 або новіша", "Needs iOS 26 or later")).foregroundStyle(.secondary)
            }
            if !status.isEmpty { Text(status).foregroundStyle(.secondary) }
        } header: {
            Text(tr("Перевод", "Переклад", "Translation"))
        } footer: {
            Text(tr("Пишете по-русски или по-украински — над подсказками появляется английский, пишете по-английски — первый включённый кириллический язык. Нажатие на строку заменяет абзац переводом. Переводит iPhone сам, текст никуда не отправляется.", "Пишете українською чи російською — над підказками з'являється англійська, пишете англійською — перша увімкнена кирилична мова. Натискання на рядок замінює абзац перекладом. Перекладає сам пристрій, текст нікуди не надсилається.", "Write in Ukrainian or Russian and the English appears above the suggestions; write in English and you see the first Cyrillic language that is on. Tap the line to replace the paragraph. Your device translates by itself, the text is not sent anywhere."))
        }
        .onAppear { check() }
    }

    /// The languages switched on for the keyboard, but English: each is translated to and from English.
    private var others: [String] {
        let on = Shared.defaults.stringArray(forKey: "langs") ?? ["ru", "en"]
        let c = ["ru", "uk", "es", "pt", "fr"].filter { on.contains($0) }
        return c.isEmpty ? ["ru"] : c
    }

    /// Downloads the next pair that is not on the iPhone yet (each pair asks once; then the next one comes).
    private func start() {
        guard #available(iOS 26.0, *) else { return }
        Task {
            let a = LanguageAvailability()
            for l in others {
                let st = await a.status(from: Locale.Language(identifier: l), to: Locale.Language(identifier: "en"))
                if st == .supported {
                    status = tr("Скачивание", "Завантаження", "Downloading") + " (\(l.uppercased()) ↔ EN)…"
                    // a new configuration each time: the download sheet comes again if it was closed
                    config = TranslationSession.Configuration(source: Locale.Language(identifier: l), target: Locale.Language(identifier: "en"))
                    return
                }
            }
            check()
        }
    }

    private func check() {
        guard #available(iOS 26.0, *) else { return }
        Task {
            let a = LanguageAvailability()
            var missing: [String] = [], unsupported = false
            for l in others {
                let st = await a.status(from: Locale.Language(identifier: l), to: Locale.Language(identifier: "en"))
                if st == .unsupported { unsupported = true } else if st != .installed { missing.append(l.uppercased()) }
            }
            status = unsupported ? tr("Перевод недоступен на этом iPhone", "Переклад недоступний на цьому пристрої", "Translation is not available on this device") : missing.isEmpty ? tr("Языки скачаны", "Мови завантажено", "Languages downloaded") : tr("Не скачаны: ", "Не завантажено: ", "Not downloaded: ") + missing.joined(separator: ", ")
        }
    }
}

@available(iOS 26.0, *)
private struct Download: ViewModifier {
    let config: TranslationSession.Configuration?
    @Binding var status: String
    let next: () -> Void
    func body(content: Content) -> some View {
        content.translationTask(config) { session in
            do {
                try await session.prepareTranslation()
                status = tr("Скачано", "Завантажено", "Downloaded")
                next()          // the other language, if it is switched on and not on the iPhone yet
            } catch {
                status = tr("Не скачалось: ", "Не завантажилося: ", "Download failed: ") + error.localizedDescription
            }
        }
    }
}

/// The keyboard's languages: the space swipe goes through the ones switched on. The ones that don't come with the app
/// are downloaded here, only at a tap.
struct LanguagesSection: View {
    @State private var on = Set(Shared.defaults.stringArray(forKey: "langs") ?? ["ru", "en"])
    @State private var loading: String?
    @State private var problem = ""
    @State private var installed = Set(LanguagePack.all.filter { $0.installedVersion != nil }.map(\.id))
    private let builtIn = [("ru", "Русский"), ("uk", "Українська"), ("en", "English")]

    var body: some View {
        Section {
            ForEach(builtIn, id: \.0) { code, title in toggle(code, title) }
            ForEach(LanguagePack.all) { p in
                if installed.contains(p.id) {
                    toggle(p.id, p.title)
                        .swipeActions {
                            Button(tr("Удалить", "Видалити", "Delete"), role: .destructive) { remove(p) }
                        }
                    if let v = p.installedVersion, v < p.version { downloadRow(p, tr("Обновить словарь", "Оновити словник", "Update the dictionary")) }
                } else {
                    downloadRow(p, p.title)
                }
            }
            if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
        } header: {
            Text(tr("Языки клавиатуры", "Мови клавіатури", "Keyboard languages"))
        } footer: {
            Text(tr("Свайп по пробелу переключает включённые языки. Хотя бы один остаётся включённым. Словари новых языков скачиваются с exokey.top один раз и дальше работают без интернета. Удалить скачанный язык: свайп влево. Клавиатура видит изменения, когда открывается заново.", "Свайп по пробілу перемикає увімкнені мови. Принаймні одна залишається увімкненою. Словники нових мов завантажуються з exokey.top один раз і далі працюють без інтернету. Видалити завантажену мову: свайп ліворуч. Клавіатура бачить зміни, коли відкривається знову.", "A swipe on the space bar goes through the languages that are on. At least one stays on. The dictionaries of new languages are downloaded from exokey.top once and then work without the internet. To delete a downloaded language, swipe it left. The keyboard sees the changes when it opens again."))
        }
    }

    private func toggle(_ code: String, _ title: String) -> some View {
        Toggle(title, isOn: Binding(get: { on.contains(code) }, set: { v in
            if v { on.insert(code) } else if on.count > 1 { on.remove(code) }
            save()
        }))
    }

    private func downloadRow(_ p: LanguagePack, _ title: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            if loading == p.id { ProgressView() } else {
                Button(tr("Скачать", "Завантажити", "Download") + " · " + ByteCountFormatter.string(fromByteCount: Int64(p.bytes), countStyle: .file)) { download(p) }
                    .disabled(loading != nil)
                    .accessibilityIdentifier("download-\(p.id)")
            }
        }
    }

    private func save() { Shared.defaults.set(Array(on), forKey: "langs") }

    private func remove(_ p: LanguagePack) {
        on.remove(p.id)
        if on.isEmpty { on.insert("en") }
        save()
        installed.remove(p.id)
        p.remove()
    }

    private func download(_ p: LanguagePack) {
        loading = p.id
        problem = ""
        Task {
            do {
                // nothing about the user goes along: a plain request for the file
                let c = URLSessionConfiguration.ephemeral
                c.timeoutIntervalForRequest = 30
                let (data, answer) = try await URLSession(configuration: c).data(from: source(p))
                if let h = answer as? HTTPURLResponse, h.statusCode != 200 { throw URLError(.badServerResponse) }
                try await Task.detached { try p.install(data) }.value
                installed.insert(p.id)
                on.insert(p.id)
                save()
            } catch LanguagePack.Failure.damaged {
                problem = tr("Файл повреждён, попробуйте ещё раз", "Файл пошкоджено, спробуйте ще раз", "The file is damaged, try again")
            } catch {
                problem = tr("Не скачалось: ", "Не завантажилося: ", "Download failed: ") + error.localizedDescription
            }
            loading = nil
        }
    }

    /// In builds made on the Mac the test robot gives a file of its own.
    private func source(_ p: LanguagePack) -> URL {
        if Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String == "1000",
           let s = ProcessInfo.processInfo.environment["EXO_LANGUAGES"], let u = URL(string: s) { return u.appendingPathComponent(p.url.lastPathComponent) }
        return p.url
    }
}

/// The word lists and the code the keyboard is built on, with the notices their licences ask to show.
struct LicensesView: View {
    private let text = Bundle.main.url(forResource: "licenses", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    var body: some View {
        ScrollView {
            Text(text).font(.footnote).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle(tr("Лицензии", "Ліцензії", "Licenses"))
    }
}
