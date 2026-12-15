import AppKit

/// Hides markup characters (`.mdMarkup`), except within `revealed`, the lines that
/// hold the cursor or selection. The text itself never changes.
///
/// Hidden glyphs are marked as control characters with zero advancement, not as null
/// glyphs: null glyphs at the start of a line attach to the previous line fragment,
/// which shifted the line into the paragraph's hanging indent and painted block
/// backgrounds one line too early.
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
            if let storage = textStorage, storage.editedMask.isEmpty {
                // An attribute edit makes the layout manager regenerate glyphs, redo
                // layout and redraw the range. Invalidating directly left lines in long
                // notes laid out as before (markup drawn but taking no width), so the
                // caret and selection fell under different characters than shown.
                storage.beginEditing()
                storage.edited(.editedAttributes, range: clamped, changeInLength: 0)
                storage.endEditing()
            } else {
                // Inside an edit: the edit's own processing re-lays out the text.
                invalidateGlyphs(forCharacterRange: clamped, changeInLength: 0, actualCharacterRange: nil)
                invalidateLayout(forCharacterRange: clamped, actualCharacterRange: nil)
            }
        }
    }

    /// Draws block decorations behind the text: code-block rectangles, quote bars and
    /// horizontal rules.
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard textStorage != nil, let container = textContainers.first else { return }
        let chars = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)

        Palette.codeBackground.setFill()
        for block in fullRanges(of: .mdCodeBlock, in: chars) {
            guard let rect = visibleLinesRect(block.range) else { continue }
            let r = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -6, dy: 0)
            NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
        }

        Palette.hairline.setFill()
        let padding = container.lineFragmentPadding
        for quote in fullRanges(of: .mdQuote, in: chars) {
            guard let rect = visibleLinesRect(quote.range), let level = quote.value as? Int else { continue }
            for i in 0..<level {
                let x = origin.x + padding + CGFloat(i) * 16
                NSRect(x: x, y: origin.y + rect.minY, width: 2, height: rect.height).fill()
            }
        }

        for rule in fullRanges(of: .mdTableRule, in: chars) {
            guard isHidden(rule.range.location), let width = rule.value as? CGFloat else { continue }
            let line = lineFragmentRect(forGlyphAt: glyphIndexForCharacter(at: rule.range.location), effectiveRange: nil)
            NSRect(x: origin.x + line.minX + padding, y: origin.y + line.midY, width: width, height: 1).fill()
        }

        for rule in fullRanges(of: .mdRule, in: chars) {
            // Only when hidden; on the cursor line the `---` source shows instead.
            guard isHidden(rule.range.location) else { continue }
            let line = lineFragmentRect(forGlyphAt: glyphIndexForCharacter(at: rule.range.location), effectiveRange: nil)
            NSRect(x: origin.x + line.minX + padding, y: origin.y + line.midY,
                   width: line.width - 2 * padding, height: 1).fill()
        }
    }

    /// Draws a checkbox over each task's invisible `[ ]` / `[x]`.
    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard let container = textContainers.first else { return }
        let chars = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        for task in fullRanges(of: .mdTask, in: chars) {
            let checked = task.value as? Bool ?? false
            let glyphs = glyphRange(forCharacterRange: task.range, actualCharacterRange: nil)
            let box = boundingRect(forGlyphRange: glyphs, in: container).offsetBy(dx: origin.x, dy: origin.y)
            // Left-aligned (so `[ ]` and the wider `[x]` line up) and centred on the
            // cap height of the body text.
            let line = lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
            let baseline = origin.y + line.minY + location(forGlyphAt: glyphs.location).y
            let side = Typography.bodySize - 1
            let midY = baseline - Typography.body.capHeight / 2
            let rect = NSRect(x: box.minX, y: midY - side / 2, width: side, height: side)
            // Palette order for checkmark.square.fill is (checkmark, square).
            let colors = checked ? [Palette.background, Palette.secondary] : [Palette.text]
            let config = NSImage.SymbolConfiguration(pointSize: side, weight: .regular)
                .applying(.init(paletteColors: colors))
            let name = checked ? "checkmark.square.fill" : "square"
            NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(config)?
                .draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }

    /// Ranges where `key` is set, each extended to its full extent (it may start or end
    /// outside `chars`), with the attribute value.
    private func fullRanges(of key: NSAttributedString.Key, in chars: NSRange) -> [(range: NSRange, value: Any)] {
        guard let storage = textStorage else { return [] }
        let all = NSRange(location: 0, length: storage.length)
        var out: [(NSRange, Any)] = []
        storage.enumerateAttribute(key, in: chars) { value, r, _ in
            guard let value else { return }
            var full = NSRange()
            _ = storage.attribute(key, at: r.location, longestEffectiveRange: &full, in: all)
            if out.last?.0 != full { out.append((full, value)) }
        }
        return out
    }

    /// Union of the line fragments holding `chars`.
    private func visibleLinesRect(_ chars: NSRange) -> NSRect? {
        let glyphs = glyphRange(forCharacterRange: chars, actualCharacterRange: nil)
        var rect = NSRect.null
        var g = glyphs.location
        while g < NSMaxRange(glyphs) {
            var lineGlyphs = NSRange()
            rect = rect.union(lineFragmentRect(forGlyphAt: g, effectiveRange: &lineGlyphs))
            g = max(NSMaxRange(lineGlyphs), g + 1)
        }
        return rect.isNull ? nil : rect
    }

    /// Hidden markup (marked `.controlCharacter` above) takes no space and is not drawn.
    func layoutManager(_ layoutManager: NSLayoutManager,
                       shouldUse action: NSLayoutManager.ControlCharacterAction,
                       forControlCharacterAt charIndex: Int) -> NSLayoutManager.ControlCharacterAction {
        if let isTab = textStorage?.attribute(.mdTablePipe, at: charIndex, effectiveRange: nil) as? Bool {
            return isTab ? .horizontalTab : .zeroAdvancement
        }
        return isHidden(charIndex) ? .zeroAdvancement : action
    }

    private func isHidden(_ charIndex: Int) -> Bool {
        guard let storage = textStorage, charIndex < storage.length else { return false }
        return storage.attribute(.mdMarkup, at: charIndex, effectiveRange: nil) != nil
            && !NSLocationInRange(charIndex, revealed)
    }

    /// Glyph for "•" in `font`, used in place of `-`, `*`, `+` list markers.
    private func bulletGlyph(_ font: NSFont) -> CGGlyph {
        var glyph: CGGlyph = 0
        var ch: UniChar = 0x2022
        CTFontGetGlyphsForCharacters(font as CTFont, &ch, &glyph, 1)
        return glyph
    }

    func layoutManager(_ layoutManager: NSLayoutManager,
                       shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties props: UnsafePointer<NSLayoutManager.GlyphProperty>,
                       characterIndexes charIndexes: UnsafePointer<Int>,
                       font aFont: NSFont,
                       forGlyphRange glyphRange: NSRange) -> Int {
        guard let storage = textStorage else { return 0 }
        var newProps: [NSLayoutManager.GlyphProperty]?
        var newGlyphs: [CGGlyph]?
        var effective = NSRange(location: 0, length: 0)
        var isMarkup = false
        for i in 0..<glyphRange.length {
            let ci = charIndexes[i]
            if !NSLocationInRange(ci, effective) {
                isMarkup = storage.attribute(.mdMarkup, at: ci, effectiveRange: &effective) != nil
            }
            if isMarkup && !NSLocationInRange(ci, revealed)
                || storage.attribute(.mdTablePipe, at: ci, effectiveRange: nil) != nil {
                if newProps == nil { newProps = Array(UnsafeBufferPointer(start: props, count: glyphRange.length)) }
                newProps![i] = .controlCharacter
            } else if storage.attribute(.mdBullet, at: ci, effectiveRange: nil) != nil {
                if newGlyphs == nil { newGlyphs = Array(UnsafeBufferPointer(start: glyphs, count: glyphRange.length)) }
                newGlyphs![i] = bulletGlyph(aFont)
            }
        }
        guard newProps != nil || newGlyphs != nil else { return 0 }
        let p = newProps ?? Array(UnsafeBufferPointer(start: props, count: glyphRange.length))
        let g = newGlyphs ?? Array(UnsafeBufferPointer(start: glyphs, count: glyphRange.length))
        p.withUnsafeBufferPointer { pp in
            g.withUnsafeBufferPointer { gg in
                setGlyphs(gg.baseAddress!, properties: pp.baseAddress!, characterIndexes: charIndexes,
                          font: aFont, forGlyphRange: glyphRange)
            }
        }
        return glyphRange.length
    }
}
