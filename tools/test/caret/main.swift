import Foundation
import CoreGraphics
// stdin: JSON from measure.py — text nodes laid out by a real browser with the true caret position
struct Case: Decodable { let name, text, sample: String; let sw, sh, x, y, w, h, cx, cy, ch: CGFloat; let lines: Int }
let cases = try! JSONDecoder().decode([Case].self, from: FileHandle.standardInput.readDataToEndOfFile())
var groups: [String: [CGFloat]] = [:], none = 0, wrongLine = 0, spent = 0.0, worst: [(CGFloat, String)] = []
for c in cases {
    let t = Date()
    // browsers report whole pixels
    let frame = CGRect(x: c.x, y: c.y, width: c.w, height: c.h).integral
    let style = CaretEstimate.style(of: c.sample, frame: CGRect(x: 0, y: 0, width: c.sw.rounded(), height: c.sh.rounded()))
    let r = CaretEstimate.caret(node: c.text, missing: 0, frame: frame, style: style)
    spent = max(spent, Date().timeIntervalSince(t))
    guard let r = r else { none += 1; continue }
    if abs(r.midY - (c.cy + c.ch / 2)) > c.ch / 2 { wrongLine += 1 }
    groups[c.lines == 1 ? "1 line" : "2+ lines", default: []].append(abs(r.minX - c.cx))
    worst.append((abs(r.minX - c.cx), "\(c.name) lines=\(c.lines)"))
}
for (k, v) in groups.sorted(by: { $0.key < $1.key }) {
    let s = v.sorted()
    print("\(k): \(s.count) cases, error px median \(Int(s[s.count / 2])), 90% \(Int(s[s.count * 9 / 10])), max \(Int(s.last!))")
}
print("not found \(none), wrong line \(wrongLine), slowest \(Int(spent * 1000)) ms")
for w in worst.sorted(by: { $0.0 > $1.0 }).prefix(8) { print("  \(Int(w.0)) px", w.1) }
