import Foundation

/// The interface language of the app and the keyboard: Russian or Ukrainian when it is the iPhone's first language,
/// English for everyone else. (The languages typed in are a separate setting.)
enum UILang {
    static let code: String = {
        let l = Locale.preferredLanguages.first ?? "en"
        return l.hasPrefix("ru") ? "ru" : l.hasPrefix("uk") ? "uk" : "en"
    }()
}

/// One interface string in the three languages.
func tr(_ ru: String, _ uk: String, _ en: String) -> String {
    UILang.code == "ru" ? ru : UILang.code == "uk" ? uk : en
}
