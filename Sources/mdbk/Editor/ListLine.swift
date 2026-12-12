import Foundation

/// The list prefix of one source line, e.g. `  - [ ] ` or `3. `. Used by the
/// keyboard behaviours (Return continues a list, Tab indents).
struct ListLine: Equatable {
    var indent: String
    /// `-`, `*`, `+`, or a number followed by `.` or `)`.
    var marker: String
    var spacing: String
    /// `[ ] ` / `[x] ` including its trailing space, or nil if not a task.
    var task: String?
    /// Text after the prefix.
    var content: String

    var prefixLength: Int { (indent + marker + spacing + (task ?? "")).utf16.count }

    private static let regex = try! NSRegularExpression(
        pattern: #"^([ \t]*)([-*+]|\d{1,9}[.)])([ \t]+)(\[[ xX]\][ \t]+)?(.*)$"#)

    /// Parses a line without its trailing newline. Returns nil if it is not a list item.
    /// An item with nothing after the marker (`- `) still counts.
    static func parse(_ line: String) -> ListLine? {
        let ns = line as NSString
        var m = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length))
        if m == nil {
            // "-" or "1." with no trailing space yet is still an (empty) item.
            m = regex.firstMatch(in: line + " ", range: NSRange(location: 0, length: ns.length + 1))
            guard m != nil else { return nil }
            return parse(line + " ")
        }
        guard let m else { return nil }
        func g(_ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        return ListLine(indent: g(1)!, marker: g(2)!, spacing: g(3)!, task: g(4), content: g(5) ?? "")
    }

    /// Prefix for the item that follows this one: same indent and bullet, next number,
    /// and an unchecked box if this is a task.
    var nextPrefix: String {
        var next = marker
        if let last = marker.last, last == "." || last == ")", let n = Int(marker.dropLast()) {
            next = "\(n + 1)\(last)"
        }
        return indent + next + spacing + (task == nil ? "" : "[ ] ")
    }
}
