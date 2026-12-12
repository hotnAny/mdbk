import AppKit
import Testing
@testable import mdbk

private let table = "| Name | Size |\n|------|-----:|\n| a | 1 |\n| longer name | 22 |\n"

private func layout(_ text: String, selection: NSRange? = nil) -> (NSTextStorage, HidingLayoutManager, NSTextContainer) {
    let storage = NSTextStorage(string: text)
    let lm = HidingLayoutManager()
    storage.addLayoutManager(lm)
    let tc = NSTextContainer(size: NSSize(width: 2000, height: 2000))
    tc.lineFragmentPadding = 0
    lm.addTextContainer(tc)
    LivePreviewStyler.apply(LivePreviewStyler.style(text, selection: selection), to: storage)
    // Cursor somewhere else: nothing revealed.
    lm.setRevealed(NSRange(location: (text as NSString).length, length: 0))
    lm.ensureLayout(for: tc)
    return (storage, lm, tc)
}

/// x of the first glyph of `needle` (n-th occurrence).
private func x(_ needle: String, _ lm: NSLayoutManager, _ text: String, occurrence: Int = 0) -> CGFloat {
    let ns = text as NSString
    var r = ns.range(of: needle)
    for _ in 0..<occurrence { r = ns.range(of: needle, range: NSRange(location: NSMaxRange(r), length: ns.length - NSMaxRange(r))) }
    let g = lm.glyphIndexForCharacter(at: r.location)
    return lm.lineFragmentRect(forGlyphAt: g, effectiveRange: nil).minX + lm.location(forGlyphAt: g).x
}

@Suite struct TableTests {
    @Test func pipesClassified() {
        let s = layout(table).0
        let ns = table as NSString
        func pipe(at i: Int) -> Bool? { s.attribute(.mdTablePipe, at: i, effectiveRange: nil) as? Bool }
        #expect(pipe(at: 0) == false)                  // leading
        #expect(pipe(at: ns.range(of: " Size").location - 1) == true)  // inner
        #expect(pipe(at: ns.range(of: "|\n").location) == false)       // trailing
    }

    @Test func headerBoldAndDelimiterHidden() {
        let s = layout(table).0
        let ns = table as NSString
        let f = s.attribute(.font, at: ns.range(of: "Name").location, effectiveRange: nil) as! NSFont
        #expect(f.fontDescriptor.symbolicTraits.contains(.bold))
        let d = ns.range(of: "|------")
        #expect(s.attribute(.mdTableRule, at: d.location, effectiveRange: nil) != nil)
        #expect(s.attribute(.mdMarkup, at: d.location + 3, effectiveRange: nil) != nil)
    }

    @Test func columnsAlign() {
        let (storage, lm, _) = layout(table)
        defer { withExtendedLifetime(storage) {} }  // a layout manager holds its storage weakly
        // Column 1 starts at the left edge on every row.
        #expect(abs(x("Name", lm, table)) < 0.5)
        #expect(abs(x("a ", lm, table)) < 0.5)
        #expect(abs(x("longer", lm, table)) < 0.5)
        // Column 2 is right-aligned: its right edges match. Compare right edges by
        // measuring the end of the last glyph of each cell.
        func right(_ needle: String) -> CGFloat {
            let ns = table as NSString
            let r = ns.range(of: needle, options: .backwards)
            let g = lm.glyphIndexForCharacter(at: NSMaxRange(r) - 1)
            let rect = lm.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: lm.textContainers[0])
            return rect.maxX
        }
        #expect(abs(right(" 1 ") - right(" 22 ")) < 1)
        #expect(right(" 22 ") > x("longer", lm, table) + 60)
    }

    @Test func leftAlignedSecondColumnLinesUp() {
        let t = "| a | B |\n|---|---|\n| WIDE ROW | Q |\n"
        let (storage, lm, _) = layout(t)
        defer { withExtendedLifetime(storage) {} }
        #expect(abs(x("B", lm, t) - x("Q", lm, t)) < 0.5)
        #expect(x("Q", lm, t) > x("WIDE", lm, t) + 40)
    }

    @Test func rawWhenSelectionInside() {
        let ns = table as NSString
        let inside = ns.lineRange(for: NSRange(location: ns.range(of: "longer").location, length: 0))
        let styled = LivePreviewStyler.style(table, selection: inside)
        #expect(styled.tables.count == 1)
        let s = NSTextStorage(string: table)
        LivePreviewStyler.apply(styled, to: s)
        #expect(s.attribute(.mdTablePipe, at: 0, effectiveRange: nil) == nil)
        #expect((s.attribute(.font, at: ns.range(of: "Name").location, effectiveRange: nil) as! NSFont).isFixedPitch)
        #expect(styled.markup.isEmpty)
    }

    @Test func escapedPipeStaysInCell() {
        let t = "| a \\| b | c |\n|---|---|\n"
        let s = layout(t).0
        let ns = t as NSString
        #expect(s.attribute(.mdTablePipe, at: ns.range(of: "\\|").location + 1, effectiveRange: nil) == nil)
    }
}
