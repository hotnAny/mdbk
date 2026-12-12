import Foundation
import Markdown

/// Converts swift-markdown source locations (1-based line, 1-based UTF-8 byte column)
/// into UTF-16 offsets, which is what NSString and NSTextStorage use.
struct SourceMap {
    private let string: String
    private var lineStarts: [String.Index] = []
    private var lineStartsUTF16: [Int] = []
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
        let start = lineStarts[line]
        let idx = string.utf8.index(start, offsetBy: max(0, loc.column - 1), limitedBy: string.utf8.endIndex)
            ?? string.utf8.endIndex
        return lineStartsUTF16[line] + string.utf16.distance(from: start, to: idx)
    }

    func range(_ r: SourceRange) -> NSRange {
        let a = offset(r.lowerBound), b = offset(r.upperBound)
        return NSRange(location: a, length: max(0, b - a))
    }
}
