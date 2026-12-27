import Foundation
import SQLite3

enum EntryKind: String, CaseIterable, Codable, Identifiable {
    case word, exception, rule, candidate, phrase, banned
    var id: String { rawValue }
}

enum EntrySource: String, Codable { case manual, learned, accepted }

struct UserEntry: Identifiable, Codable, Hashable {
    var id: Int64 = 0
    var word: String
    var lang: Lang
    var kind: EntryKind
    var target: String?        // rule: replacement text
    var targetLang: Lang?      // rule: layout of replacement
    var uses: Int = 0
    var undos: Int = 0
    var created: Date = Date()
    var lastUsed: Date = Date()
    var source: EntrySource = .manual
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Local user dictionary, exceptions, rules and learning stats. SQLite (WAL) — crash-safe.
final class UserStore: ObservableObject {
    static let shared = UserStore()
    private var db: OpaquePointer?
    @Published private(set) var entries: [UserEntry] = []
    /// The spell checker and the autocomplete read the store from background queues while typing writes to it:
    /// every in-memory cache access goes through this lock (a race here crashed ExoKey).
    private let lock = NSRecursiveLock()
    private var index: [String: Int] = [:]   // key(kind,lang,word) -> entries index

    /// Application Support (a test points it somewhere else).
    static var base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

    static var dir: URL {
        let u = base
            .appendingPathComponent("ExoKey", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var dbURL: URL { dir.appendingPathComponent("user.sqlite") }

    init() {
        restoreIfLost()
        open()
        load()
        loadNgrams()
    }

    private func open() {
        guard sqlite3_open(Self.dbURL.path, &db) == SQLITE_OK else { db = nil; return }
        defer { fileID = Self.inode(Self.dbURL) }
        exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;")
        exec("""
        CREATE TABLE IF NOT EXISTS entries(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          word TEXT NOT NULL, lang TEXT NOT NULL, kind TEXT NOT NULL,
          target TEXT, target_lang TEXT,
          uses INTEGER NOT NULL DEFAULT 0, undos INTEGER NOT NULL DEFAULT 0,
          created REAL NOT NULL, last_used REAL NOT NULL, source TEXT NOT NULL,
          UNIQUE(kind, lang, word));
        """)
        exec("CREATE TABLE IF NOT EXISTS ngrams(key TEXT PRIMARY KEY, count INTEGER NOT NULL DEFAULT 0)")
        exec("CREATE TABLE IF NOT EXISTS style(id INTEGER PRIMARY KEY AUTOINCREMENT, app TEXT, lang TEXT, text TEXT UNIQUE, at REAL)")
        // Learned bans (erased suggestions: "т", "и", "the", "что") cut almost every suggestion — no longer made;
        // remove the old ones. Bans added by hand stay.
        exec("DELETE FROM entries WHERE kind='banned' AND source='learned'")
    }

    @discardableResult
    private func exec(_ sql: String) -> Bool {
        sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK
    }

    private static func key(_ k: EntryKind, _ l: Lang, _ w: String) -> String { "\(k.rawValue)|\(l.rawValue)|\(w)" }

    private func load() {
        lock.lock(); defer { lock.unlock() }
        var out: [UserEntry] = []
        var st: OpaquePointer?
        var whole = false       // a failed read (the file was deleted) must not empty the memory: it is the last copy
        let sql = "SELECT id,word,lang,kind,target,target_lang,uses,undos,created,last_used,source FROM entries"
        if sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK {
            while true {
                let step = sqlite3_step(st)
                guard step == SQLITE_ROW else { whole = step == SQLITE_DONE; break }
                func s(_ i: Int32) -> String? { sqlite3_column_text(st, i).map { String(cString: $0) } }
                guard let w = s(1), let l = Lang(rawValue: s(2) ?? ""), let k = EntryKind(rawValue: s(3) ?? "") else { continue }
                out.append(UserEntry(id: sqlite3_column_int64(st, 0), word: w, lang: l, kind: k,
                                     target: s(4), targetLang: s(5).flatMap(Lang.init(rawValue:)),
                                     uses: Int(sqlite3_column_int(st, 6)), undos: Int(sqlite3_column_int(st, 7)),
                                     created: Date(timeIntervalSince1970: sqlite3_column_double(st, 8)),
                                     lastUsed: Date(timeIntervalSince1970: sqlite3_column_double(st, 9)),
                                     source: EntrySource(rawValue: s(10) ?? "") ?? .manual))
            }
        }
        sqlite3_finalize(st)
        guard whole else { Log.write("store: read failed, the words in memory stay"); return }
        entries = out
        rebuildIndex()
    }

    private func rebuildIndex() {
        index = [:]
        for (i, e) in entries.enumerated() { index[Self.key(e.kind, e.lang, e.word)] = i }
        wordsByLang = [:]
        for e in entries where e.kind == .word { wordsByLang[e.lang, default: []].append(e.word) }
    }
    private var wordsByLang: [Lang: [String]] = [:]

    // MARK: queries (hot path, in memory)

    func find(_ kind: EntryKind, _ lang: Lang, _ word: String) -> UserEntry? {
        lock.lock(); defer { lock.unlock() }
        return index[Self.key(kind, lang, word)].map { entries[$0] }
    }

    /// Rules noted by the app itself only count fixes and undos; the engine follows the user's own ones.
    func isCounter(_ e: UserEntry) -> Bool { e.kind == .rule && e.source != .manual }

    func isWord(_ w: String, _ l: Lang) -> Bool { find(.word, l, w) != nil }
    func isException(_ w: String, _ l: Lang) -> Bool { find(.exception, l, w) != nil }
    func hasPrefix(_ p: String, _ l: Lang) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return wordsByLang[l]?.contains { $0.hasPrefix(p) } ?? false
    }

    // MARK: mutations

    /// Insert or replace an entry. Returns error text on conflict.
    @discardableResult
    func upsert(_ e: UserEntry) -> String? {
        var st: OpaquePointer?
        let sql = """
        INSERT INTO entries(word,lang,kind,target,target_lang,uses,undos,created,last_used,source)
        VALUES(?,?,?,?,?,?,?,?,?,?)
        ON CONFLICT(kind,lang,word) DO UPDATE SET target=excluded.target, target_lang=excluded.target_lang,
          uses=excluded.uses, undos=excluded.undos, last_used=excluded.last_used, source=excluded.source
        """
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return lastError }
        defer { sqlite3_finalize(st) }
        bind(st, 1, e.word); bind(st, 2, e.lang.rawValue); bind(st, 3, e.kind.rawValue)
        bind(st, 4, e.target); bind(st, 5, e.targetLang?.rawValue)
        sqlite3_bind_int(st, 6, Int32(e.uses)); sqlite3_bind_int(st, 7, Int32(e.undos))
        sqlite3_bind_double(st, 8, e.created.timeIntervalSince1970)
        sqlite3_bind_double(st, 9, e.lastUsed.timeIntervalSince1970)
        bind(st, 10, e.source.rawValue)
        guard sqlite3_step(st) == SQLITE_DONE else { return lastError }
        load()
        return nil
    }

    func delete(_ e: UserEntry) {
        var st: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM entries WHERE kind=? AND lang=? AND word=?", -1, &st, nil) == SQLITE_OK {
            bind(st, 1, e.kind.rawValue); bind(st, 2, e.lang.rawValue); bind(st, 3, e.word)
            sqlite3_step(st)
        }
        sqlite3_finalize(st)
        load()
    }

    /// Everything: words, rules, phrases, counters, the user's sentences; VACUUM leaves no traces of them in the file.
    func deleteAll() {
        lock.lock(); defer { lock.unlock() }
        exec("DELETE FROM entries; DELETE FROM ngrams; DELETE FROM style;")
        exec("VACUUM; PRAGMA wal_checkpoint(TRUNCATE);")
        ngramCache = [:]
        load()
        renewBackups()
    }

    /// Learning: reset counters of learned rules/candidates.
    func resetLearning() {
        exec("DELETE FROM entries WHERE source='learned'; UPDATE entries SET uses=0, undos=0;")
        load()
        renewBackups()
    }

    // MARK: n-gram counters (phrases typed / suggestions accepted / rejected) — no reload, cheap

    private var ngramCache: [String: Int]?

    /// Increments a counter and returns the new value.
    @discardableResult
    func bump(_ key: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        let n = (ngramCache?[key] ?? 0) + 1
        ngramCache?[key] = n
        var st: OpaquePointer?
        if sqlite3_prepare_v2(db, "INSERT INTO ngrams(key,count) VALUES(?,1) ON CONFLICT(key) DO UPDATE SET count=count+1", -1, &st, nil) == SQLITE_OK {
            bind(st, 1, key)
            sqlite3_step(st)
        }
        sqlite3_finalize(st)
        return n
    }

    func setCount(_ key: String, _ n: Int) {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        ngramCache?[key] = n > 0 ? n : nil
        var st: OpaquePointer?
        let sql = n > 0 ? "INSERT OR REPLACE INTO ngrams(key,count) VALUES(?,?)" : "DELETE FROM ngrams WHERE key=?"
        if sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK {
            bind(st, 1, key)
            if n > 0 { sqlite3_bind_int(st, 2, Int32(clamping: n)) }
            sqlite3_step(st)
        }
        sqlite3_finalize(st)
    }

    /// The word was corrected: this time doesn't count towards learning it.
    func unlearn(_ word: String, _ lang: Lang) {
        let k = "seen:\(lang.rawValue):\(word)", n = count(k)
        if n > 0 { setCount(k, n - 1) }
        if var c = find(.candidate, lang, word), c.source == .learned {
            c.uses -= 1
            if c.uses > 0 { upsert(c) } else { delete(c) }
        }
    }

    func clearStats() {
        lock.lock(); defer { lock.unlock() }
        exec("DELETE FROM ngrams WHERE key LIKE 'stat:%'")
        ngramCache = nil
        renewBackups()
    }

    func count(_ key: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        return ngramCache?[key] ?? 0
    }

    private func loadNgrams() {
        lock.lock(); defer { lock.unlock() }
        var m: [String: Int] = [:]
        var st: OpaquePointer?
        var whole = false
        if sqlite3_prepare_v2(db, "SELECT key,count FROM ngrams", -1, &st, nil) == SQLITE_OK {
            while true {
                let step = sqlite3_step(st)
                guard step == SQLITE_ROW else { whole = step == SQLITE_DONE; break }
                if let k = sqlite3_column_text(st, 0) { m[String(cString: k)] = Int(sqlite3_column_int(st, 1)) }
            }
        }
        sqlite3_finalize(st)
        if whole || ngramCache == nil { ngramCache = m }
    }

    /// Removes the entries and counters picked by the caller, from the copies too.
    func forget(entry: (UserEntry) -> Bool, counter: (String) -> Bool) -> (entries: Int, counters: Int) {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        let es = entries.filter(entry), ks = (ngramCache ?? [:]).keys.filter(counter)
        guard !es.isEmpty || !ks.isEmpty else { return (0, 0) }
        exec("BEGIN")
        var st: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM entries WHERE kind=? AND lang=? AND word=?", -1, &st, nil) == SQLITE_OK {
            for e in es {
                bind(st, 1, e.kind.rawValue); bind(st, 2, e.lang.rawValue); bind(st, 3, e.word)
                sqlite3_step(st); sqlite3_reset(st)
            }
        }
        sqlite3_finalize(st); st = nil
        if sqlite3_prepare_v2(db, "DELETE FROM ngrams WHERE key=?", -1, &st, nil) == SQLITE_OK {
            for k in ks { bind(st, 1, k); sqlite3_step(st); sqlite3_reset(st); ngramCache?[k] = nil }
        }
        sqlite3_finalize(st)
        exec("COMMIT")
        load()
        renewBackups()
        return (es.count, ks.count)
    }

    /// Clears personalization of autocomplete: learned/accepted phrases and counters.
    func clearPersonalization() {
        lock.lock(); defer { lock.unlock() }
        exec("DELETE FROM ngrams; DELETE FROM entries WHERE kind IN ('phrase','banned') AND source != 'manual';")
        ngramCache = [:]
        load()
        renewBackups()
    }

    var phrases: [UserEntry] { entries.filter { $0.kind == .phrase } }
    var banned: [UserEntry] { entries.filter { $0.kind == .banned } }

    /// User dictionary words starting with prefix, most used first.
    /// Counters whose key starts with `prefix`: (rest of the key, count).
    func counts(withPrefix prefix: String) -> [(rest: String, count: Int)] {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        return (ngramCache ?? [:]).compactMap { k, n in k.hasPrefix(prefix) && k.count > prefix.count ? (String(k.dropFirst(prefix.count)), n) : nil }
    }

    /// Words the user has typed (counts, no text), for completing the current word.
    func typedWordCompletions(_ prefix: String, _ l: Lang) -> [(word: String, count: Int)] {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        let k = "uw:\(l.rawValue):\(prefix)"
        let head = "uw:\(l.rawValue):".count
        return (ngramCache ?? [:]).compactMap { key, n in
            key.hasPrefix(k) && key.count > k.count ? (String(key.dropFirst(head)), n) : nil
        }
    }

    func userCompletions(_ prefix: String, _ l: Lang) -> [String] {
        lock.lock(); defer { lock.unlock() }
        return (wordsByLang[l] ?? []).filter { $0.hasPrefix(prefix) && $0 != prefix }
    }

    // MARK: writing style (opt-in): the user's own finished sentences

    func styleAdd(_ text: String, app: String, lang: Lang) {
        var st: OpaquePointer?
        if sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO style(app,lang,text,at) VALUES(?,?,?,?)", -1, &st, nil) == SQLITE_OK {
            bind(st, 1, app); bind(st, 2, lang.rawValue); bind(st, 3, text)
            sqlite3_bind_double(st, 4, Date().timeIntervalSince1970)
            sqlite3_step(st)
        }
        sqlite3_finalize(st)
        exec("DELETE FROM style WHERE id NOT IN (SELECT id FROM style ORDER BY at DESC LIMIT 400)")
    }

    /// Newest sentences: same app first, then same language.
    func styleExamples(app: String?, lang: Lang, limit: Int) -> [String] {
        var out: [String] = []
        var st: OpaquePointer?
        let sql = "SELECT text FROM style WHERE lang=? ORDER BY (app=?) DESC, at DESC LIMIT ?"
        if sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK {
            bind(st, 1, lang.rawValue); bind(st, 2, app ?? "")
            sqlite3_bind_int(st, 3, Int32(limit))
            while sqlite3_step(st) == SQLITE_ROW {
                if let t = sqlite3_column_text(st, 0) { out.append(String(cString: t)) }
            }
        }
        sqlite3_finalize(st)
        return out.reversed()
    }

    func styleCount() -> Int {
        var st: OpaquePointer?
        var n = 0
        if sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM style", -1, &st, nil) == SQLITE_OK, sqlite3_step(st) == SQLITE_ROW {
            n = Int(sqlite3_column_int(st, 0))
        }
        sqlite3_finalize(st)
        return n
    }

    func styleClear() { exec("DELETE FROM style") }

    private var lastError: String { db.map { String(cString: sqlite3_errmsg($0)) } ?? "no database" }

    private func bind(_ st: OpaquePointer?, _ i: Int32, _ v: String?) {
        if let v = v { sqlite3_bind_text(st, i, v, -1, SQLITE_TRANSIENT) } else { sqlite3_bind_null(st, i) }
    }

    // MARK: learning helpers

    func touch(_ kind: EntryKind, _ lang: Lang, _ word: String, uses: Int = 0, undos: Int = 0,
               target: String? = nil, targetLang: Lang? = nil, source: EntrySource = .learned) -> UserEntry {
        var e = find(kind, lang, word) ?? UserEntry(word: word, lang: lang, kind: kind, source: source)
        e.uses += uses
        e.undos += undos
        if let t = target { e.target = t }
        if let tl = targetLang { e.targetLang = tl }
        e.lastUsed = Date()
        upsert(e)
        return e
    }

    // MARK: import / export

    func exportJSON(to url: URL) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(entries).write(to: url, options: .atomic)
    }

    @discardableResult
    func importJSON(from url: URL) throws -> Int {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let list = try dec.decode([UserEntry].self, from: Data(contentsOf: url))
        exec("BEGIN")
        var n = 0
        for e in list where upsertNoReload(e) { n += 1 }
        exec("COMMIT")
        load()
        return n
    }

    private func upsertNoReload(_ e: UserEntry) -> Bool {
        var st: OpaquePointer?
        let sql = """
        INSERT OR REPLACE INTO entries(word,lang,kind,target,target_lang,uses,undos,created,last_used,source)
        VALUES(?,?,?,?,?,?,?,?,?,?)
        """
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(st) }
        bind(st, 1, e.word); bind(st, 2, e.lang.rawValue); bind(st, 3, e.kind.rawValue)
        bind(st, 4, e.target); bind(st, 5, e.targetLang?.rawValue)
        sqlite3_bind_int(st, 6, Int32(e.uses)); sqlite3_bind_int(st, 7, Int32(e.undos))
        sqlite3_bind_double(st, 8, e.created.timeIntervalSince1970)
        sqlite3_bind_double(st, 9, e.lastUsed.timeIntervalSince1970)
        bind(st, 10, e.source.rawValue)
        return sqlite3_step(st) == SQLITE_DONE
    }

    func backup(to url: URL) throws {
        lock.lock(); defer { lock.unlock() }
        _ = checkFile()
        let fm = FileManager.default
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).new")
        try? fm.removeItem(at: tmp)
        guard Self.copy(db, to: tmp) else {
            try? fm.removeItem(at: tmp)
            throw NSError(domain: "ExoKey", code: 1, userInfo: [NSLocalizedDescriptionKey: lastError])
        }
        if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
        try fm.moveItem(at: tmp, to: url)
    }

    func restore(from url: URL) throws {
        sqlite3_close(db); db = nil
        for ext in ["", "-wal", "-shm"] {
            let p = URL(fileURLWithPath: Self.dbURL.path + ext)
            try? FileManager.default.removeItem(at: p)
        }
        try FileManager.default.copyItem(at: url, to: Self.dbURL)
        ngramCache = nil
        open()
        load()
    }

    // MARK: protection against a deleted data folder

    /// Uninstallers (AppCleaner's SmartDelete) take the data folder away together with a deleted second copy of ExoKey.
    /// The open file goes on working then, and everything is lost at the next start: seen on 2026-12-11, -24 and -26.
    /// So: copies in a folder of their own, a check of the file, and the newest copy comes back by itself.
    static var backupDir: URL { base.appendingPathComponent("top.exo.dictionary-copies", isDirectory: true) }
    private static let keptBackups = 7
    private var fileID: UInt64?
    /// Set when the data was lost and came back; the app tells the user.
    private(set) var restoredFromCopy = false

    private static func inode(_ u: URL) -> UInt64? {
        ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.systemFileNumber] as? NSNumber)?.uint64Value
    }

    /// Copies the open database (not the file at its path, which may be gone).
    private static func copy(_ from: OpaquePointer?, to url: URL) -> Bool {
        var out: OpaquePointer?
        defer { sqlite3_close(out) }
        guard let from, sqlite3_open(url.path, &out) == SQLITE_OK,
              let b = sqlite3_backup_init(out, "main", from, "main") else { return false }
        let done = sqlite3_backup_step(b, -1) == SQLITE_DONE
        return sqlite3_backup_finish(b) == SQLITE_OK && done
    }

    private static var backups: [URL] {      // newest first; the names are dates
        ((try? FileManager.default.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "sqlite" && !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// One copy a day, the last seven. An empty store is not copied. The user's sentences (`style`) are left out.
    func autoBackup() {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        guard !entries.isEmpty || !(ngramCache ?? [:]).isEmpty else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.backupDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let url = Self.backupDir.appendingPathComponent(f.string(from: Date()) + ".sqlite")
        let tmp = Self.backupDir.appendingPathComponent(".new.sqlite")
        try? fm.removeItem(at: tmp)
        defer { for ext in ["-wal", "-shm", "-journal"] { try? fm.removeItem(atPath: tmp.path + ext) } }
        var ok = Self.copy(db, to: tmp)
        if ok {
            var c: OpaquePointer?
            ok = sqlite3_open(tmp.path, &c) == SQLITE_OK
                && sqlite3_exec(c, "PRAGMA journal_mode=DELETE; DELETE FROM style; VACUUM;", nil, nil, nil) == SQLITE_OK
            sqlite3_close(c)
        }
        // rename() replaces today's copy in one step: there is always a whole one
        guard ok, rename(tmp.path, url.path) == 0 else {
            try? fm.removeItem(at: tmp)
            Log.write("store: copy failed")
            return
        }
        for old in Self.backups.dropFirst(Self.keptBackups) { try? fm.removeItem(at: old) }
    }

    /// The user cleared something: the old copies must not keep it.
    private func renewBackups() {
        for u in Self.backups { try? FileManager.default.removeItem(at: u) }
        autoBackup()
    }

    private func restoreIfLost() {
        guard Self.inode(Self.dbURL) == nil, let last = Self.backups.first else { return }
        for ext in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: Self.dbURL.path + ext) }
        do {
            try FileManager.default.copyItem(at: last, to: Self.dbURL)
            restoredFromCopy = true
            Log.write("store: the database was gone, back from the copy \(last.lastPathComponent)")
        } catch { Log.write("store: the copy did not come back: \(error.localizedDescription)") }
    }

    /// The file was deleted or moved away while ExoKey runs: written again from memory. True when that happened.
    /// (macOS lets SQLite read nothing from a deleted file, error 6922, so its own copy function is no help here.)
    func checkFile() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let id = fileID, Self.inode(Self.dbURL) != id else { return false }
        let words = entries, counts = ngramCache ?? [:]
        sqlite3_close_v2(db); db = nil
        let other = Self.inode(Self.dbURL) != nil      // somebody put another database there: it counts
        if !other {
            for ext in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: Self.dbURL.path + ext) }
        }
        open()
        if !other {
            exec("BEGIN")
            for e in words { _ = upsertNoReload(e) }
            var st: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO ngrams(key,count) VALUES(?,?)", -1, &st, nil) == SQLITE_OK {
                for (k, n) in counts {
                    bind(st, 1, k); sqlite3_bind_int(st, 2, Int32(clamping: n))
                    sqlite3_step(st); sqlite3_reset(st)
                }
            }
            sqlite3_finalize(st)
            exec("COMMIT")
        }
        load()
        loadNgrams()
        Log.write("store: the database was gone; now \(entries.count) entries, \(ngramCache?.count ?? 0) counters")
        return true
    }
}
