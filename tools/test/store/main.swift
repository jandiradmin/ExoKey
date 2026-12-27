import Foundation

// The store survives a deleted data folder. Run:
// xcrun swiftc -o /tmp/st tools/test/store/main.swift Sources/ExoKey/UserStore.swift Sources/ExoKey/WordDictionary.swift Sources/ExoKey/Log.swift && /tmp/st
setbuf(stdout, nil)
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL", what) } }
let fm = FileManager.default
let base = fm.temporaryDirectory.appendingPathComponent("exokey-store-test-\(UUID().uuidString)")
UserStore.base = base
defer { try? fm.removeItem(at: base) }

func fill(_ s: UserStore) {
    s.upsert(UserEntry(word: "alpha", lang: .en, kind: .word))
    for _ in 0..<3 { _ = s.bump("next:a b") }
    s.styleAdd("A private sentence.", app: "x", lang: .en)
}
func good(_ s: UserStore, _ what: String) {
    check(s.isWord("alpha", .en), what + ": word"); check(s.count("next:a b") == 3, what + ": habits")
}

var s = UserStore()
check(!s.restoredFromCopy, "first start"); s.autoBackup()
check(!fm.fileExists(atPath: UserStore.backupDir.path), "an empty store is not copied")
fill(s); s.autoBackup()
check(!s.checkFile(), "file in place")

// moved to the Trash, then the Trash emptied, while running
let trash = base.appendingPathComponent("Trash")
try! fm.moveItem(at: UserStore.dir, to: trash)
try! fm.removeItem(at: trash)
s.upsert(UserEntry(word: "gamma", lang: .en, kind: .word))     // fails, and must not empty the memory
good(s, "memory after a failed write")
check(s.checkFile(), "loss noticed"); good(s, "deleted while running")
check(!s.checkFile(), "noticed once")
s.upsert(UserEntry(word: "beta", lang: .en, kind: .word))
s = UserStore(); good(s, "next start"); check(s.isWord("beta", .en), "writes go to the new file")

// deleted while not running
s.autoBackup()
try! fm.removeItem(at: UserStore.dir)
s = UserStore(); check(s.restoredFromCopy, "came back from the copy"); good(s, "from the copy")
check(s.styleCount() == 0, "sentences are not in the copy")

// typos written down by earlier versions
s.upsert(UserEntry(word: "alhpa", lang: .en, kind: .candidate, source: .learned)); _ = s.bump("uw:en:alhpa")
let n = s.forget(entry: { $0.word == "alhpa" }, counter: { $0.hasSuffix(":alhpa") })
check(n == (1, 1) && s.find(.candidate, .en, "alhpa") == nil && s.count("uw:en:alhpa") == 0, "typos forgotten")
good(s, "the rest stays")

// Backup… after a deletion
try! fm.removeItem(at: UserStore.dir)
let file = base.appendingPathComponent("b.sqlite")
do { try s.backup(to: file) } catch { check(false, "backup: \(error)") }
_ = s.checkFile(); s.deleteAll(); check(!s.isWord("alpha", .en), "deleted")
try! s.restore(from: file); good(s, "restore")

// "Delete all" reaches the copies too
s.styleAdd("Another private sentence.", app: "x", lang: .en); s.deleteAll()
check(s.count("next:a b") == 0 && s.styleCount() == 0, "habits and sentences deleted")
let raw = ["", "-wal"].compactMap { try? Data(contentsOf: URL(fileURLWithPath: UserStore.dbURL.path + $0)) }
check(!raw.contains { $0.range(of: Data("private sentence".utf8)) != nil || $0.range(of: Data("alpha".utf8)) != nil }, "no traces in the file")
check(((try? fm.contentsOfDirectory(atPath: UserStore.backupDir.path)) ?? []).isEmpty, "copies deleted")
try! fm.removeItem(at: UserStore.dir)
s = UserStore(); check(!s.isWord("alpha", .en) && s.count("next:a b") == 0, "cleared data stays cleared")
print(failed == 0 ? "ok" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
