import Foundation

/// Diagnostic log without typed text: ~/Library/Logs/ExoKey.log
enum Log {
    private static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/ExoKey.log")
    private static let q = DispatchQueue(label: "exokey.log")
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"; return f }()

    /// Debug only: the words involved, when the hidden default `logWords` is on (off by default — the log has no text).
    /// `defaults write app.exokey.ExoKey logWords -bool true`
    static func words(_ s: @autoclosure () -> String) -> String {
        UserDefaults.standard.bool(forKey: "logWords") ? " «\(s())»" : ""
    }

    /// The log is kept under ~5 MB: the older part moves to ExoKey.1.log (one previous file is kept).
    private static let maxBytes: UInt64 = 5 << 20
    private static var writes = 0

    private static func rotateIfNeeded() {
        writes += 1
        guard writes % 500 == 1 else { return }          // the first write, then every 500
        let fm = FileManager.default
        guard let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? UInt64, size > maxBytes else { return }
        let old = url.deletingLastPathComponent().appendingPathComponent("ExoKey.1.log")
        try? fm.removeItem(at: old)
        try? fm.moveItem(at: url, to: old)
    }

    static func write(_ s: String) {
        let line = "\(fmt.string(from: Date())) \(s)\n"
        q.async {
            rotateIfNeeded()
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
            } else {
                try? line.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }
}
