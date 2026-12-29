import Foundation
import CryptoKit

/// A keyboard language that doesn't come with the app: one compressed file from exokey.top, downloaded only when the
/// user taps "Download" in the ExoKey app (the keyboard itself has no network without Full Access). Made by
/// tools/pack_language.py. Its size and SHA-256 are written here: a file that differs is never used.
struct LanguagePack: Identifiable {
    let id: String              // "es"
    let title: String
    let version: Int            // a new dictionary = a new version, and a new file name
    let bytes: Int
    let sha256: String

    static let all = [
        LanguagePack(id: "es", title: "Español", version: 1, bytes: 2_725_834,
                     sha256: "2c0fa6b00fb5bcca7e972b5b97c1b19c258536b9624315cb2e91aec8d850a926"),
        LanguagePack(id: "pt", title: "Português", version: 1, bytes: 4_943_001,
                     sha256: "c3b1ab1dc61dab55c07a8e5f6ca6dd006e4c8cce8aa2db195ecc095ae4c00fc3"),
        LanguagePack(id: "fr", title: "Français", version: 1, bytes: 1_810_944,
                     sha256: "afee5c7cf7906748a4303df444ca5a5f48d935cd25ce977a59c5682bcd714171"),
    ]

    static let group = "group.com.jandiradmin.exokeymobile"
    /// Shared with the keyboard; not in the backup (it can be downloaded again).
    static let folder: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("Library/Languages")

    var url: URL { URL(string: "https://exokey.top/download/languages/\(id)-\(version).exolang")! }
    private var mark: URL? { Self.folder?.appendingPathComponent("\(id).version") }
    var installedVersion: Int? { mark.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.flatMap(Int.init) }

    enum Failure: Error { case damaged, storage }

    /// The file: a line of JSON (`[["exd", size], …]`), then the files one after another; all of it deflated.
    func install(_ packed: Data) throws {
        guard packed.count == bytes, SHA256.hash(data: packed).map({ String(format: "%02x", $0) }).joined() == sha256 else { throw Failure.damaged }
        let d = try (packed as NSData).decompressed(using: .zlib) as Data
        guard let nl = d.firstIndex(of: 10), let list = try JSONSerialization.jsonObject(with: d[..<nl]) as? [[Any]] else { throw Failure.damaged }
        guard var folder = Self.folder, let mark else { throw Failure.storage }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? folder.setResourceValues(v)
        var at = nl + 1
        var files: [(String, Data)] = []
        for item in list {
            guard item.count == 2, let ext = item[0] as? String, ["exd", "unv", "nam", "ngr"].contains(ext),
                  let n = item[1] as? Int, n >= 0, at + n <= d.count else { throw Failure.damaged }
            files.append((ext, d[at..<(at + n)]))
            at += n
        }
        // the words last: the keyboard takes the language for installed when they are there
        for (ext, data) in files.sorted(by: { $0.0 != "exd" && $1.0 == "exd" }) {
            try data.write(to: folder.appendingPathComponent("\(id).\(ext)"), options: .atomic)
        }
        try String(version).write(to: mark, atomically: true, encoding: .utf8)
    }

    func remove() {
        guard let folder = Self.folder else { return }
        for ext in ["exd", "unv", "nam", "ngr", "version"] { try? FileManager.default.removeItem(at: folder.appendingPathComponent("\(id).\(ext)")) }
    }
}
