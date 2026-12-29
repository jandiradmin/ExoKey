import Foundation

/// Words a keyboard must not come up with by itself: obscene and sexual ones are never suggested and never put in
/// by a correction. What the user types themself stays as typed. Shared by the iPhone keyboard (and the Mac app).
/// By stems, not whole words: Slavic words have many forms.
enum Decency {
    /// At the start of a word, after a usual prefix too ("на-", "за-", "от-" …).
    private static let prefixes = "(?:(?:на|за|от|отъ|о|об|объ|вы|вз|взъ|до|по|под|подъ|пере|при|про|раз|разъ|рас|с|съ|у|из|изъ|не|ни|долбо|зі|зʼ|з|від|роз|пере|obs?c?)-?)?"
    /// These may stand after a prefix: obscene (ru, uk).
    private static let cyr = [
        "ху[йеяюиєї](?!д|в|т)", "хуйл", "пизд", "пізд", "еба(?:[тлншр]|с(?!т))", "ебу", "ебё", "еби[тсш]", "ебл[аио]", "ёб", "їб", "йоб(?!м)", "єба",
        "бляд", "блят", "бля$", "мудак", "мудил", "муда[кч]", "залуп", "манд[аоу]вош", "пид[оа]р", "підар", "гандон", "шлюх", "курв",
        "говн[оаеу]", "говнюк", "гівн", "лайн[оа]$", "дроч", "срат[ьи]", "сра[лк]", "жоп", "дуп[аиоу]$",
        "онан", "мастурб", "трахн", "трахат", "трахал",
    ]
    /// These only at the start ("упорно" and "спорный" are fine).
    private static let cyrStart = [
        "минет", "мінет", "порн", "секс(?!т)", "оргазм", "эротик", "еротик", "пенис", "пеніс", "вагин", "вагін", "вульв", "клитор", "клітор",
        "сперм", "эрекц", "ерекц", "эякул", "еякул", "проститу", "куннил", "анальн", "сись[кк]", "сиськ", "педофил", "педофіл",
    ]
    private static let lat = [
        "fuck", "motherf", "shit", "bullshit", "cunt", "bitch", "whor", "slut", "dick(?:s|head.*|less|wad)?$", "cock(?:s|y|suck.*|head)?$", "puss(?:y|ies)$", "asshol", "bastard", "nigg",
        "fagg", "masturb", "porn", "sex(?!t)", "orgasm", "penis", "vagin", "clitor", "blowjob", "handjob", "ejacul", "dildo", "wank", "jerkoff", "boner", "boob(?:s|ies)?$", "tits?$",
        "rapist", "pedophil", "onani",
        // Spanish
        "put(?:a|as|o|os|ita|itas|ada|adas|ero|on|ón|illa)$", "hijoput", "hijueput", "mierd", "jod(?:er|id|as?$|e$|ete)", "coño", "follar", "foll(?:ada|ando|ado|amos|o)$",
        "gilipoll", "pendej", "chinga", "vergas?$", "cabr(?:on|ón)", "polla(?:s|zo)?$", "maric(?:a|on|ón)", "culos?$", "culazo", "cojon", "zorras?$", "tetas?$", "tetona", "mamada", "orgías?$",
        // Portuguese
        "caralh", "porra", "buceta", "boceta", "fod(?:a|as|am|er|e|em|eu|ido|ida|endo|ase|a-se)$", "foda-se", "fudid", "merda", "viad(?:o|os|inho)$", "cuzão", "cuzao", "punhet", "piroca", "xoxota",
        "bichas?$", "cona$", "paneleir", "vadias?$", "putaria", "putinh", "put(?:ão|ões)$",
        // French
        "put(?:ain|ains|e|es)$", "merd(?:e|es|ique|eux|euse|ier)$", "emmerd", "démerd", "connard", "connass", "connes?$", "enculé?", "encul", "salop(?:e|es|ard|ards|erie|eries)$", "bais(?:er|é|ée|ent|ez|es|ait|ais)$",
        "couill", "chattes?$", "nichons?$", "branl", "foutre$", "pétasse", "pouffiass", "chi(?:er|é|ant|ante|ants|asse)$", "niqu(?:er|é|ez)", "enfoir", "pédés?$", "tapettes?$", "culs?$", "trouduc", "bordels?$", "suce(?:r|s|z|use)?$", "gouines?$", "sodomi", "éjacul",
    ]
    private static let re = try! NSRegularExpression(pattern: "^(?:" + prefixes + "(?:" + cyr.joined(separator: "|") + ")|(?:" + cyrStart.joined(separator: "|") + ")|(?:" + lat.joined(separator: "|") + "))")

    static func isRude(_ text: String) -> Bool {
        text.lowercased().replacingOccurrences(of: "’", with: "'").split { !($0.isLetter || $0 == "'") }.contains {
            let w = String($0)
            return re.firstMatch(in: w, range: NSRange(w.startIndex..., in: w)) != nil
        }
    }
}
