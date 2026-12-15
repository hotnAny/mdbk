import Foundation
import Markdown

/// Converts swift-markdown source locations (1-based line, 1-based UTF-8 byte column)
/// into UTF-16 offsets, which is what NSString and NSTextStorage use.
struct SourceMap {
    private let string: String
    private var lineStarts: [String.Index] = []
    private var lineStartsUTF16: [Int] = []
    /// Per-line column corrections in UTF-8 bytes (0-based line → bytes to subtract).
    private var shifts: [Int: Int] = [:]
    let utf16Count: Int

    init(_ string: String) {
        self.string = string
        var starts = [string.startIndex]
        var u16 = [0]
        var prev = string.startIndex
        var offset = 0
        let utf8 = string.utf8
        var i = utf8.startIndex
        while i != utf8.endIndex {
            let next = utf8.index(after: i)
            if utf8[i] == UInt8(ascii: "\n") {
                offset += string.utf16.distance(from: prev, to: next)
                starts.append(next)
                u16.append(offset)
                prev = next
            }
            i = next
        }
        lineStarts = starts
        lineStartsUTF16 = u16
        utf16Count = string.utf16.count
    }

    func offset(_ loc: SourceLocation) -> Int {
        let line = loc.line - 1
        guard line >= 0, line < lineStarts.count else { return utf16Count }
        return offset(line: line, byte: max(0, loc.column - 1 - (shifts[line] ?? 0)))
    }

    private func offset(line: Int, byte: Int) -> Int {
        let start = lineStarts[line]
        let idx = string.utf8.index(start, offsetBy: byte, limitedBy: string.utf8.endIndex)
            ?? string.utf8.endIndex
        return lineStartsUTF16[line] + string.utf16.distance(from: start, to: idx)
    }

    /// cmark reports columns on a lazy continuation line (an unindented line that
    /// continues a paragraph inside a list item or quote) as if the line were indented
    /// to the container's content, so they point too far right. For each line, the
    /// first Text node whose string is found in the source at its reported column, or
    /// some bytes to the left of it, gives that line's correction.
    mutating func correctLazyLines(_ doc: Markup) {
        var done = Set<Int>()
        func visit(_ node: Markup) {
            if let text = node as? Text, let r = node.range, r.lowerBound.line == r.upperBound.line {
                let line = r.lowerBound.line - 1
                guard line >= 0, line < lineStarts.count, !done.contains(line) else { return }
                let column = r.lowerBound.column - 1
                let length = r.upperBound.column - r.lowerBound.column
                let utf8 = string.utf8
                guard text.string.utf8.count == length,
                      let end = utf8.index(lineStarts[line], offsetBy: column + length, limitedBy: utf8.endIndex)
                else { return }
                for d in 0...column
                where utf8[utf8.index(end, offsetBy: -d - length)..<utf8.index(end, offsetBy: -d)]
                    .elementsEqual(text.string.utf8) {
                    if d > 0 { shifts[line] = d }
                    done.insert(line)
                    return
                }
                return
            }
            for child in node.children { visit(child) }
        }
        visit(doc)
    }

    func range(_ r: SourceRange) -> NSRange {
        let a = offset(r.lowerBound), b = offset(r.upperBound)
        return NSRange(location: a, length: max(0, b - a))
    }
}
