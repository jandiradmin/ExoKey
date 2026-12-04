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

    static var dir: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ExoKey", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var dbURL: URL { dir.appendingPathComponent("user.sqlite") }

    private init() {
        open()
        load()
    }

    private func open() {
        guard sqlite3_open(Self.dbURL.path, &db) == SQLITE_OK else { db = nil; return }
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
        let sql = "SELECT id,word,lang,kind,target,target_lang,uses,undos,created,last_used,source FROM entries"
        if sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK {
            while sqlite3_step(st) == SQLITE_ROW {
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
        // update the in-memory copy instead of reading the whole table again (this runs at word ends, while typing)
        lock.lock(); defer { lock.unlock() }
        let k = Self.key(e.kind, e.lang, e.word)
        if let i = index[k] {
            var u = e
            u.id = entries[i].id
            u.created = entries[i].created
            entries[i] = u
        } else {
            var u = e
            u.id = sqlite3_last_insert_rowid(db)
            entries.append(u)
            index[k] = entries.count - 1
            if u.kind == .word { wordsByLang[u.lang, default: []].append(u.word) }
        }
        return nil
    }

    func delete(_ e: UserEntry) {
        var st: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM entries WHERE kind=? AND lang=? AND word=?", -1, &st, nil) == SQLITE_OK {
            bind(st, 1, e.kind.rawValue); bind(st, 2, e.lang.rawValue); bind(st, 3, e.word)
            sqlite3_step(st)
        }
        sqlite3_finalize(st)
        lock.lock(); defer { lock.unlock() }
        if let i = index[Self.key(e.kind, e.lang, e.word)] {
            entries.remove(at: i)
            rebuildIndex()
        }
    }

    func deleteAll(kind: EntryKind? = nil, source: EntrySource? = nil) {
        var conds: [String] = []
        if let k = kind { conds.append("kind='\(k.rawValue)'") }
        if let s = source { conds.append("source='\(s.rawValue)'") }
        exec("DELETE FROM entries" + (conds.isEmpty ? "" : " WHERE " + conds.joined(separator: " AND ")))
        load()
    }

    /// Learning: reset counters of learned rules/candidates.
    func resetLearning() {
        exec("DELETE FROM entries WHERE source='learned'; UPDATE entries SET uses=0, undos=0;")
        load()
    }

    // MARK: n-gram counters (phrases typed / suggestions accepted / rejected) — no reload, cheap

    private var ngramCache: [String: Int]?
    /// Lookups that ran over every counter on each suggestion (slow after months of typing):
    /// typed words by language + first two letters ("en:pr" → word → count) and word pairs by the first word
    /// ("ub:en:external " → next word → count). Kept in step with `ngramCache`, under `lock`.
    private var uwIndex: [String: [String: Int]] = [:]
    private var ubIndex: [String: [String: Int]] = [:]
    /// Counters of single words / pairs typed once are dropped when there are more than this many.
    private static let maxNgrams = 200_000

    private func indexNgram(_ key: String, _ n: Int) {
        if key.hasPrefix("uw:") {
            let rest = key.dropFirst(3)                       // "en:word"
            guard rest.count > 3 else { return }
            let word = String(rest.dropFirst(3))
            uwIndex[String(rest.prefix(3)) + String(word.prefix(2)), default: [:]][word] = n
        } else if key.hasPrefix("ub:"), let sp = key.firstIndex(of: " ") {
            let head = String(key[...sp])                     // "ub:en:prev "
            let next = String(key[key.index(after: sp)...])
            guard !next.isEmpty else { return }
            ubIndex[head, default: [:]][next] = n
        }
    }

    private func setNgramCache(_ m: [String: Int]) {
        ngramCache = m
        uwIndex = [:]
        ubIndex = [:]
        for (k, n) in m { indexNgram(k, n) }
    }

    /// Increments a counter and returns the new value.
    @discardableResult
    func bump(_ key: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        let n = (ngramCache?[key] ?? 0) + 1
        ngramCache?[key] = n
        indexNgram(key, n)
        var st: OpaquePointer?
        if sqlite3_prepare_v2(db, "INSERT INTO ngrams(key,count) VALUES(?,1) ON CONFLICT(key) DO UPDATE SET count=count+1", -1, &st, nil) == SQLITE_OK {
            bind(st, 1, key)
            sqlite3_step(st)
        }
        sqlite3_finalize(st)
        return n
    }

    func clearStats() {
        lock.lock(); defer { lock.unlock() }
        exec("DELETE FROM ngrams WHERE key LIKE 'stat:%'")
        ngramCache = nil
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
        if sqlite3_prepare_v2(db, "SELECT key,count FROM ngrams", -1, &st, nil) == SQLITE_OK {
            while sqlite3_step(st) == SQLITE_ROW {
                if let k = sqlite3_column_text(st, 0) { m[String(cString: k)] = Int(sqlite3_column_int(st, 1)) }
            }
        }
        sqlite3_finalize(st)
        if m.count > Self.maxNgrams {
            // months of typing: forget words and pairs seen only once (the rest still completes and learns)
            exec("DELETE FROM ngrams WHERE count <= 1 AND (key LIKE 'uw:%' OR key LIKE 'ub:%')")
            m = m.filter { !($0.value <= 1 && ($0.key.hasPrefix("uw:") || $0.key.hasPrefix("ub:"))) }
            Log.write("ngrams: pruned to \(m.count)")
        }
        setNgramCache(m)
    }

    /// Clears personalization of autocomplete: learned/accepted phrases and counters.
    func clearPersonalization() {
        lock.lock(); defer { lock.unlock() }
        exec("DELETE FROM ngrams; DELETE FROM entries WHERE kind IN ('phrase','banned') AND source != 'manual';")
        setNgramCache([:])
        load()
    }

    var phrases: [UserEntry] { entries.filter { $0.kind == .phrase } }
    var banned: [UserEntry] { entries.filter { $0.kind == .banned } }

    /// User dictionary words starting with prefix, most used first.
    /// Counters whose key starts with `prefix`: (rest of the key, count).
    func counts(withPrefix prefix: String) -> [(rest: String, count: Int)] {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        if prefix.hasPrefix("ub:"), prefix.hasSuffix(" "), prefix.filter({ $0 == " " }).count == 1 {
            return (ubIndex[prefix] ?? [:]).map { ($0.key, $0.value) }
        }
        return (ngramCache ?? [:]).compactMap { k, n in k.hasPrefix(prefix) && k.count > prefix.count ? (String(k.dropFirst(prefix.count)), n) : nil }
    }

    /// Words the user has typed (counts, no text), for completing the current word.
    func typedWordCompletions(_ prefix: String, _ l: Lang) -> [(word: String, count: Int)] {
        lock.lock(); defer { lock.unlock() }
        if ngramCache == nil { loadNgrams() }
        if prefix.count >= 2 {
            let bucket = uwIndex["\(l.rawValue):" + String(prefix.prefix(2))] ?? [:]
            return bucket.compactMap { w, n in w.hasPrefix(prefix) && w.count > prefix.count ? (w, n) : nil }
        }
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
        exec("PRAGMA wal_checkpoint(FULL)")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        try FileManager.default.copyItem(at: Self.dbURL, to: url)
    }

    func restore(from url: URL) throws {
        sqlite3_close(db); db = nil
        for ext in ["", "-wal", "-shm"] {
            let p = URL(fileURLWithPath: Self.dbURL.path + ext)
            try? FileManager.default.removeItem(at: p)
        }
        try FileManager.default.copyItem(at: url, to: Self.dbURL)
        open()
        load()
    }
}
