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
                Section("Включить клавиатуру") {
                    Text("1. Настройки → Основные → Клавиатура → Клавиатуры")
                    Text("2. Новые клавиатуры → ExoKey, затем ExoKey → Полный доступ")
                    Text("3. Здесь в поле ниже: зажмите 🌐 и выберите ExoKey")
                    Button("Открыть настройки") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Section {
                    Button("Подключить контакты") { loadContacts() }
                    if !contactsStatus.isEmpty { Text(contactsStatus).foregroundStyle(.secondary) }
                    TextField("Мои e-mail (через запятую)", text: $myEmails)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: myEmails) { _, v in Shared.defaults.set(v, forKey: "myEmails") }
                } header: {
                    Text("Имена и e-mail")
                } footer: {
                    Text("Имена и адреса остаются на iPhone. Клавиатура подсказывает адрес, когда набираете «имя@» или пишете в поле e-mail; «@Имя» — карточка контакта: что вставить (имя, телефон, e-mail, компания). После изменений в контактах нажмите «Подключить контакты» ещё раз.")
                }
                Section {
                    TextEditor(text: $abbreviations)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 110)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onChange(of: abbreviations) { _, v in Shared.defaults.set(v, forKey: "abbreviations") }
                } header: {
                    Text("Сокращения")
                } footer: {
                    Text("Одно на строку: «те = т.е. | то есть». Пока набираете «те», варианты стоят в строке подсказок — нажмите нужный. Можно два слова: «и тд = и так далее». Клавиатура видит изменения, когда открывается заново.")
                }
                LanguagesSection()
                TranslationSection()
                Section("Проверка") {
                    TextField("Печатайте здесь", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("testField")
                }
                Section("Как пользоваться") {
                    Text("Свайп по пробелу — EN ↔ RU")
                    Text("Долгое нажатие: е → ё, ь → ъ, цифры → символы, точка → ? , !")
                    Text("Два пробела — точка. Двойное нажатие ⇧ — Caps Lock.")
                    Text("Калькулятор: 200+15%= → 230")
                }
            }
            .navigationTitle("ExoKey")
            .onAppear { refreshStatus() }
        }
    }

    private func refreshStatus() {
        guard let url = Shared.contactsURL, let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([SharedContact].self, from: data) else { return }
        contactsStatus = "Контактов: \(list.count), e-mail: \(list.reduce(0) { $0 + $1.e.count })"
    }

    private func loadContacts() {
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { ok, _ in
            guard ok else {
                DispatchQueue.main.async { contactsStatus = "Нет доступа: Настройки → ExoKey → Контакты" }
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
            Toggle("Перевод над подсказками", isOn: $on)
                .onChange(of: on) { _, v in Shared.defaults.set(v, forKey: "translate") }
            if #available(iOS 26.0, *) {
                Button("Скачать языки для перевода") { start() }
                    .modifier(Download(config: config as? TranslationSession.Configuration, status: $status, next: { start() }))
            } else {
                Text("Нужна iOS 26 или новее").foregroundStyle(.secondary)
            }
            if !status.isEmpty { Text(status).foregroundStyle(.secondary) }
        } header: {
            Text("Перевод")
        } footer: {
            Text("Пишете по-русски или по-украински — над подсказками появляется английский, пишете по-английски — первый включённый кириллический язык. Нажатие на строку заменяет абзац переводом. Переводит iPhone сам, текст никуда не отправляется.")
        }
        .onAppear { check() }
    }

    /// The Cyrillic languages switched on for the keyboard: each is translated to and from English.
    private var cyrillic: [String] {
        let on = Shared.defaults.stringArray(forKey: "langs") ?? ["ru", "en"]
        let c = ["ru", "uk"].filter { on.contains($0) }
        return c.isEmpty ? ["ru"] : c
    }

    /// Downloads the next pair that is not on the iPhone yet (each pair asks once; then the next one comes).
    private func start() {
        guard #available(iOS 26.0, *) else { return }
        Task {
            let a = LanguageAvailability()
            for l in cyrillic {
                let st = await a.status(from: Locale.Language(identifier: l), to: Locale.Language(identifier: "en"))
                if st == .supported {
                    status = "Скачивание (\(l == "uk" ? "украинский" : "русский") ↔ английский)…"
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
            for l in cyrillic {
                let st = await a.status(from: Locale.Language(identifier: l), to: Locale.Language(identifier: "en"))
                if st == .unsupported { unsupported = true } else if st != .installed { missing.append(l == "uk" ? "украинский" : "русский") }
            }
            status = unsupported ? "Перевод недоступен на этом iPhone" : missing.isEmpty ? "Языки скачаны" : "Не скачаны: " + missing.joined(separator: ", ")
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
                status = "Скачано"
                next()          // the other language, if it is switched on and not on the iPhone yet
            } catch {
                status = "Не скачалось: \(error.localizedDescription)"
            }
        }
    }
}

/// The keyboard's languages: the space swipe goes through the ones switched on.
struct LanguagesSection: View {
    @State private var on = Set(Shared.defaults.stringArray(forKey: "langs") ?? ["ru", "en"])
    private let all = [("ru", "Русский"), ("uk", "Українська"), ("en", "English")]

    var body: some View {
        Section {
            ForEach(all, id: \.0) { code, title in
                Toggle(title, isOn: Binding(get: { on.contains(code) }, set: { v in
                    if v { on.insert(code) } else if on.count > 1 { on.remove(code) }
                    Shared.defaults.set(Array(on), forKey: "langs")
                }))
            }
        } header: {
            Text("Языки клавиатуры")
        } footer: {
            Text("Свайп по пробелу переключает включённые языки. Хотя бы один остаётся включённым. Клавиатура видит изменения, когда открывается заново.")
        }
    }
}
