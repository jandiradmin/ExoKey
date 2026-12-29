import Foundation

/// How a sentence ends when the user presses space twice: "? " for a question ("А как прошло", "Где ты"),
/// "! " for a greeting or thanks ("Привет, Саша", "Дякую"), else ". ". Russian, Ukrainian, English, Spanish, Portuguese, French.
/// Shared by the Mac app and the iPhone keyboard.
enum SentenceEnd {
    /// The words of a piece of text (lower case, letters only).
    static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !($0.isLetter || $0 == "-" || $0 == "'" || $0 == "’") }).map(String.init)
    }

    // words a question starts with (ru, uk, en)
    private static let questionStarts: Set<String> = [
        "кто", "что", "где", "когда", "куда", "откуда", "почему", "зачем", "отчего", "как", "какой", "какая", "какое",
        "какие", "каков", "сколько", "чей", "чья", "чьё", "чье", "чьи", "который", "которая", "которое", "разве", "неужели",
        "хто", "що", "де", "коли", "куди", "звідки", "чому", "навіщо", "як", "який", "яка", "яке", "які", "скільки",
        "чий", "чия", "чиє", "чиї", "котрий", "хіба", "невже", "чи",
        "who", "what", "where", "when", "why", "how", "which", "whose", "whom",
        "do", "does", "did", "is", "are", "am", "was", "were", "can", "could", "will", "would", "should", "shall", "may",
        "have", "has",
        "qué", "quién", "quiénes", "cuándo", "dónde", "adónde", "cómo", "cuál", "cuáles", "cuánto", "cuánta", "cuántos", "cuántas",
        "quem", "onde", "aonde", "cadê", "quando", "qual", "quais", "quanto", "quanta", "quantos", "quantas",
        "comment", "pourquoi", "quand", "où", "qui", "quel", "quelle", "quels", "quelles", "combien", "lequel", "laquelle",
        "est-ce", "avez-vous", "êtes-vous", "pouvez-vous", "voulez-vous", "savez-vous", "allez-vous", "pourriez-vous",
    ]
    /// Question words of one language that are ordinary words in another ("como siempre" in Spanish).
    private static let ownStarts: [String: Set<String>] = ["pt": ["que", "como"], "fr": ["que"]]
    /// A French verb with its subject after it: "peux-tu", "a-t-il", "sont-elles" ("-vous" is an order as often: "taisez-vous").
    private static let inverted = ["-tu", "-je", "-il", "-elle", "-ils", "-elles", "-on"]
    /// "когда приду, позвоню" / "when I come, I'll call" / "как только…" are not questions
    private static let clauseStarts: Set<String> = ["когда", "коли", "when", "quando", "quand", "как", "як", "если", "якщо", "if"]

    /// Words a question may start with before the question word: "А как прошло", "Ну что", "И где он"
    /// ("так" is not one: "так что я пошёл" is not a question).
    private static let leadIns: Set<String> = ["а", "и", "но", "ну", "кстати", "слушай", "скажи", "скажите",
                                               "і", "й", "але", "до", "речі", "слухай", "and", "but", "oh", "so",
                                               "y", "pero", "entonces", "oye", "por", "para", "de", "con", "en", "desde", "hasta",
                                               "e", "mas", "então", "o", "com", "em", "até",
                                               "et", "mais", "alors", "donc", "à", "pour", "avec", "dans", "depuis", "bon", "ben"]

    /// Greetings, thanks, wishes: the sentence ends with "!" ("Привет!", "Добрый день, Саша!", "Спасибо большое!").
    private static let exclaims: [[String]] = [
        ["привет"], ["приветик"], ["здравствуй"], ["здравствуйте"], ["добрый", "день"], ["добрый", "вечер"],
        ["доброе", "утро"], ["доброй", "ночи"], ["спокойной", "ночи"], ["хорошего", "дня"], ["хорошего", "вечера"],
        ["с", "днём", "рождения"], ["с", "днем", "рождения"], ["поздравляю"], ["спасибо"], ["благодарю"], ["ура"],
        ["удачи"], ["до", "встречи"], ["до", "свидания"], ["всего", "доброго"], ["всего", "хорошего"],
        ["всего", "наилучшего"], ["будьте", "здоровы"], ["будь", "здоров"], ["с", "праздником"],
        ["с", "новым", "годом"], ["отлично"], ["супер"], ["класс"],
        ["привіт"], ["вітаю"], ["добрий", "день"], ["добрий", "вечір"], ["доброго", "ранку"], ["добраніч"],
        ["на", "добраніч"], ["дякую"], ["щиро", "дякую"], ["до", "побачення"], ["з", "днем", "народження"],
        ["зі", "святом"], ["з", "новим", "роком"], ["гарного", "дня"], ["бажаю"],
        ["hi"], ["hello"], ["hey"], ["good", "morning"], ["good", "evening"], ["good", "night"], ["thanks"],
        ["thank", "you"], ["congratulations"], ["happy", "birthday"], ["happy", "new", "year"], ["great"], ["awesome"],
        ["hola"], ["gracias"], ["muchas", "gracias"], ["buenos", "días"], ["buenas", "tardes"], ["buenas", "noches"], ["felicidades"],
        ["feliz", "cumpleaños"], ["feliz", "navidad"], ["feliz", "año", "nuevo"], ["enhorabuena"], ["adiós"], ["bienvenido"], ["bienvenida"],
        ["olá"], ["oi"], ["obrigado"], ["obrigada"], ["muito", "obrigado"], ["muito", "obrigada"], ["bom", "dia"], ["boa", "tarde"], ["boa", "noite"],
        ["parabéns"], ["feliz", "aniversário"], ["feliz", "natal"], ["feliz", "ano", "novo"], ["tchau"], ["até", "logo"], ["até", "amanhã"], ["bem-vindo"], ["bem-vinda"],
        ["bonjour"], ["bonsoir"], ["salut"], ["coucou"], ["merci"], ["bonne", "nuit"], ["bonne", "journée"], ["bonne", "soirée"], ["bonne", "année"],
        ["félicitations"], ["joyeux", "anniversaire"], ["bon", "anniversaire"], ["joyeux", "noël"], ["au", "revoir"], ["à", "bientôt"], ["à", "demain"],
        ["bienvenue"], ["bravo"], ["bon", "appétit"],
    ]
    /// Said alone only: "Пока!" but "пока я дома".
    private static let exclaimsAlone: Set<String> = ["пока", "бувай", "bye", "ок", "ok"]

    /// What double space ends the sentence with: "? " for a question, "! " for a greeting, else ". ".
    static func mark(_ before: String, lang: String = "") -> String {
        if isQuestion(before, lang: lang) { return "? " }
        let sentence = before.split(omittingEmptySubsequences: false, whereSeparator: { ".!?…\n".contains($0) }).last ?? ""
        let ws = words(String(sentence))
        if ws.count == 1, exclaimsAlone.contains(ws[0]) { return "! " }
        // the greeting itself and at most two more words: a name ("Привет, Саша"), "спасибо за помощь"
        if exclaims.contains(where: { g in ws.count >= g.count && ws.count <= g.count + 2 && Array(ws.prefix(g.count)) == g }) {
            return "! "
        }
        return ". "
    }

    /// Is the sentence being typed a question: starts with a question word (after "а", "ну"…), or has the particle
    /// "ли" ("знаешь ли ты", "можно ли")?
    static func isQuestion(_ before: String, lang: String = "") -> Bool {
        let sentence = before.split(omittingEmptySubsequences: false, whereSeparator: { ".!?…\n".contains($0) }).last ?? ""
        var ws = words(String(sentence))
        // a greeting first: the question is what follows ("Привет, как дела", "Саша привет как ты")
        if let g = exclaims.first(where: { g in ws.count > g.count && Array(ws.prefix(g.count)) == g }) {
            let parts = sentence.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count >= 2, words(String(parts[0])).count <= g.count + 2 {
                return isQuestion(parts.dropFirst().joined(separator: ","), lang: lang)
            }
            ws.removeFirst(g.count)
        }
        if sentence.contains("¿") || ws.dropFirst().contains("ли") { return true }
        // "А ты завтра придёшь", "А вы" — asking back
        if ws.count >= 2, ws[0] == "а", ["ты", "вы", "you"].contains(ws[1]) { return true }
        while ws.count > 1, leadIns.contains(ws[0]) { ws.removeFirst() }
        guard let first = ws.first else { return false }
        if lang == "fr" {
            if first.hasPrefix("qu'") || first.hasPrefix("qu’") { return first.dropFirst(3).hasPrefix("est-ce") }
            if inverted.contains(where: { first.hasSuffix($0) }) { return true }
            // "tu viens où", "tu fais quoi"
            if ws.count >= 2, let last = ws.last, ["quoi", "où", "comment", "combien"].contains(last) { return true }
        }
        guard questionStarts.contains(first) || ownStarts[lang]?.contains(first) == true else { return false }
        if clauseStarts.contains(first), sentence.contains(",") { return false }
        if ws.count >= 2, first == "как" || first == "як", ws[1] == "только" || ws[1] == "тільки" { return false }
        return true
    }
}
