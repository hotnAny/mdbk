import AppKit

/// Hides markup characters (`.mdMarkup`) as null glyphs, except within `revealed`,
/// the lines that hold the cursor or selection. The text itself never changes.
final class HidingLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    private(set) var revealed = NSRange(location: 0, length: 0)

    override init() {
        super.init()
        delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Moves the revealed range and re-lays out the lines it left and entered.
    func setRevealed(_ range: NSRange) {
        guard range != revealed else { return }
        let old = revealed
        revealed = range
        let length = textStorage?.length ?? 0
        for r in [old, range] {
            let clamped = NSIntersectionRange(r, NSRange(location: 0, length: length))
            guard clamped.length > 0 else { continue }
            invalidateGlyphs(forCharacterRange: clamped, changeInLength: 0, actualCharacterRange: nil)
            invalidateLayout(forCharacterRange: clamped, actualCharacterRange: nil)
        }
    }

    /// Paints one rectangle behind each code block, spanning the line fragments of its
    /// visible glyphs (hidden fence glyphs are skipped).
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage else { return }
        let chars = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let all = NSRange(location: 0, length: storage.length)
        var blocks: [NSRange] = []
        storage.enumerateAttribute(.mdCodeBlock, in: chars) { value, r, _ in
            guard value != nil else { return }
            // Extend to the whole block, which may start or end outside the drawn range.
            var full = NSRange()
            _ = storage.attribute(.mdCodeBlock, at: r.location, longestEffectiveRange: &full, in: all)
            blocks.append(full)
        }
        Palette.codeBackground.setFill()
        for block in blocks {
            let glyphs = glyphRange(forCharacterRange: block, actualCharacterRange: nil)
            var rect = NSRect.null
            var g = glyphs.location
            while g < NSMaxRange(glyphs) {
                if propertyForGlyph(at: g) != .null {
                    rect = rect.union(lineFragmentRect(forGlyphAt: g, effectiveRange: nil))
                }
                g += 1
            }
            guard !rect.isNull else { continue }
            rect = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -6, dy: 0)
            NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
        }
    }

    func layoutManager(_ layoutManager: NSLayoutManager,
                       shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties props: UnsafePointer<NSLayoutManager.GlyphProperty>,
                       characterIndexes charIndexes: UnsafePointer<Int>,
                       font aFont: NSFont,
                       forGlyphRange glyphRange: NSRange) -> Int {
        guard let storage = textStorage else { return 0 }
        var changed: [NSLayoutManager.GlyphProperty]?
        var effective = NSRange(location: 0, length: 0)
        var isMarkup = false
        for i in 0..<glyphRange.length {
            let ci = charIndexes[i]
            if !NSLocationInRange(ci, effective) {
                isMarkup = storage.attribute(.mdMarkup, at: ci, effectiveRange: &effective) != nil
            }
            guard isMarkup, !NSLocationInRange(ci, revealed) else { continue }
            if changed == nil { changed = Array(UnsafeBufferPointer(start: props, count: glyphRange.length)) }
            changed![i] = .null
        }
        guard let changed else { return 0 }
        changed.withUnsafeBufferPointer {
            setGlyphs(glyphs, properties: $0.baseAddress!, characterIndexes: charIndexes,
                      font: aFont, forGlyphRange: glyphRange)
        }
        return glyphRange.length
    }
}
