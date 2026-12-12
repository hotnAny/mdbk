import AppKit
import Testing
@testable import mdbk

/// Small deterministic random generator (tests must be reproducible).
private struct LCG {
    var state: UInt64
    mutating func next(_ n: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 33) % UInt64(n))
    }
}

private let sample = """
# Title

Intro with **bold** and `code`.
Second line of the paragraph.

- one
- [ ] task
    - nested

> quote
> > deeper

| A | B |
|---|--:|
| x | 1 |

```swift
let x = 1
```

Setext
------

1. first
2. second

---

Last [link](a.md).
"""

/// Applies one edit to `storage` through the incremental styler, mirroring what the
/// editor does, and returns the edit.
@discardableResult
private func edit(_ storage: NSTextStorage, _ styler: IncrementalStyler, at loc: Int, delete: Int, insert: String) -> NSRange {
    let ns = storage.string as NSString
    let old = NSRange(location: loc, length: delete)
    let deleted = ns.substring(with: old)
    let oldLines = ns.substring(with: ns.lineRange(for: old))
    storage.replaceCharacters(in: old, with: insert)
    let ns2 = storage.string as NSString
    let newLines = ns2.substring(with: ns2.lineRange(for: NSRange(location: loc, length: (insert as NSString).length)))
    let risky = IncrementalStyler.isRisky(deleted: deleted, inserted: insert, lines: [oldLines, newLines])
    styler.restyleEdit(storage, oldRange: old, newLength: (insert as NSString).length, risky: risky, selection: nil)
    return old
}

private func fullStyle(_ text: String) -> NSTextStorage {
    let s = NSTextStorage(string: text)
    LivePreviewStyler.apply(LivePreviewStyler.style(text), to: s)
    return s
}

/// First index where two attributed strings differ, for a readable failure.
private func firstDifference(_ a: NSAttributedString, _ b: NSAttributedString) -> String? {
    guard a.string == b.string else { return "strings differ" }
    for i in 0..<a.length {
        let x = a.attributes(at: i, effectiveRange: nil) as NSDictionary
        let y = b.attributes(at: i, effectiveRange: nil) as NSDictionary
        if !x.isEqual(y) {
            let ns = a.string as NSString
            let line = ns.substring(with: ns.lineRange(for: NSRange(location: i, length: 0)))
            return "index \(i) in line \(line.debugDescription): \(x) vs \(y)"
        }
    }
    return nil
}

@Suite struct IncrementalTests {
    /// Random edits (including garbled Markdown) restyled incrementally must match a
    /// full restyle. A few mismatches remain on garbled text, where cmark's block
    /// ranges depend on distant context; the editor repairs them with a full restyle
    /// in the background after typing pauses. This test bounds their rate.
    @Test func randomEditsMatchFullRestyle() {
        var total = 0, mismatches: [String] = []
        for seed: UInt64 in 1...16 {
            var rng = LCG(state: seed)
            let storage = NSTextStorage(string: sample)
            let styler = IncrementalStyler()
            styler.restyleAll(storage, selection: nil)
            let pieces = ["a", " ", "\n", "\n\n", "*", "**", "-", "- ", "# ", "|", "> ", "`", "x | y", "1. ", "[ ] ", "---", "=="]
            for step in 0..<60 {
                let len = storage.length
                let loc = rng.next(len + 1)
                let delete = rng.next(3) == 0 ? min(rng.next(6), len - loc) : 0
                let insert = rng.next(4) == 0 ? "" : pieces[rng.next(pieces.count)]
                edit(storage, styler, at: loc, delete: delete, insert: insert)
                total += 1
                if let diff = firstDifference(storage, fullStyle(storage.string)) {
                    mismatches.append("seed \(seed) step \(step): \(diff.prefix(80))")
                    styler.restyleAll(storage, selection: nil)  // resync, as the editor does
                }
            }
        }
        let rate = Double(mismatches.count) / Double(total)
        print("INCREMENTAL mismatches \(mismatches.count)/\(total)")
        #expect(rate <= 0.01, "\(mismatches.count)/\(total) mismatches: \(mismatches.prefix(5))")
    }

    /// Typing at the end of lines (the common case: words, new lines, list items,
    /// headings, emphasis) must match a full restyle exactly.
    @Test func typingAtLineEndsMatchesExactly() {
        var rng = LCG(state: 42)
        let storage = NSTextStorage(string: sample)
        let styler = IncrementalStyler()
        styler.restyleAll(storage, selection: nil)
        let pieces = ["word", " ", "\n", "\n- item", "\n1. step", " **bold**", " `code`", "\n\n## Heading\n", "\n> quoted", "\n- [ ] todo"]
        for step in 0..<300 {
            let ns = storage.string as NSString
            let line = ns.lineRange(for: NSRange(location: rng.next(ns.length + 1), length: 0))
            var loc = NSMaxRange(line)
            if loc > 0, ns.character(at: loc - 1) == 0x0A { loc -= 1 }
            let before = storage.string
            let backspace = rng.next(6) == 0 && loc > line.location
            edit(storage, styler, at: backspace ? loc - 1 : loc, delete: backspace ? 1 : 0,
                 insert: backspace ? "" : pieces[rng.next(pieces.count)])
            let diff = firstDifference(storage, fullStyle(storage.string))
            #expect(diff == nil, "step \(step) at \(loc) on \(before.debugDescription): \(diff ?? "")")
            if diff != nil { return }
        }
    }

    @Test func typingInParagraphIsIncremental() {
        let storage = NSTextStorage(string: sample)
        let styler = IncrementalStyler()
        styler.restyleAll(storage, selection: nil)
        let loc = (sample as NSString).range(of: "Intro").location
        edit(storage, styler, at: loc, delete: 0, insert: "z")
        #expect(styler.fullCount == 1)
    }

    @Test func fenceEditFallsBackToFull() {
        let storage = NSTextStorage(string: sample)
        let styler = IncrementalStyler()
        styler.restyleAll(storage, selection: nil)
        edit(storage, styler, at: 0, delete: 0, insert: "```\n")
        #expect(styler.fullCount == 2)
        #expect(firstDifference(storage, fullStyle(storage.string)) == nil)
    }
}
