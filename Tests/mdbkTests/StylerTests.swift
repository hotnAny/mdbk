import AppKit
import Testing
@testable import mdbk

/// Markup substrings found by the styler, in order.
private func markup(_ text: String) -> [String] {
    let ns = text as NSString
    return LivePreviewStyler.style(text).markup.map { ns.substring(with: $0) }
}

/// Attributes at the first occurrence of `needle` after styling.
private func attrs(_ text: String, at needle: String) -> [NSAttributedString.Key: Any] {
    let storage = NSTextStorage(string: text)
    LivePreviewStyler.apply(LivePreviewStyler.style(text), to: storage)
    let r = (text as NSString).range(of: needle)
    return storage.attributes(at: r.location, effectiveRange: nil)
}

private func font(_ a: [NSAttributedString.Key: Any]) -> NSFont { a[.font] as! NSFont }
private func isBold(_ f: NSFont) -> Bool { f.fontDescriptor.symbolicTraits.contains(.bold) }
private func isItalic(_ f: NSFont) -> Bool { f.fontDescriptor.symbolicTraits.contains(.italic) }

@Suite struct SourceMapTests {
    @Test func convertsUTF8ColumnsToUTF16() {
        // "é" is 2 UTF-8 bytes / 1 UTF-16 unit; "😀" is 4 bytes / 2 units.
        let map = SourceMap("é😀x\nab")
        #expect(map.offset(.init(line: 1, column: 7, source: nil)) == 3)  // x
        #expect(map.offset(.init(line: 2, column: 2, source: nil)) == 6)  // b
    }
}

@Suite struct StylerTests {
    @Test func headingMarkerIsMarkup() {
        #expect(markup("# Title") == ["# "])
        let closing = markup("### Deep ###")
        #expect(closing == ["### ", " ###"], "got \(closing)")
    }

    @Test func headingFontScales() {
        let f = font(attrs("## Sub", at: "Sub"))
        #expect(f.pointSize == Typography.headingSize(2))
        #expect(isBold(f))
    }

    @Test func emphasisDelimiters() {
        #expect(markup("a **b** c") == ["**", "**"])
        #expect(markup("a _b_ c") == ["_", "_"])
        #expect(markup("a ~~b~~ c") == ["~~", "~~"])
    }

    @Test func lazyContinuationLineDelimiters() {
        // An unindented line after a list item continues its paragraph. cmark gives
        // that line's inline positions as if it were indented to the item content.
        let m = markup("- one\n**Human Factors**\n- two")
        #expect(m == ["**", "**"], "got \(m)")  // also: the next item's "-" stays visible
    }

    @Test func nestedEmphasisCombinesTraits() {
        let f = font(attrs("***both***", at: "both"))
        #expect(isBold(f) && isItalic(f))
    }

    @Test func strikethroughAttribute() {
        #expect(attrs("~~gone~~", at: "gone")[.strikethroughStyle] != nil)
    }

    @Test func inlineCode() {
        #expect(markup("x `code` y") == ["`", "`"])
        #expect(markup("x ``a`b`` y") == ["``", "``"])
        let a = attrs("x `code` y", at: "code")
        #expect(font(a).isFixedPitch)
        #expect(a[.backgroundColor] != nil)
    }

    @Test func linkHidesSyntaxAndKeepsDestination() {
        #expect(markup("see [docs](https://x.org) now") == ["[", "](https://x.org)"])
        let a = attrs("see [docs](https://x.org) now", at: "docs")
        #expect(a[.mdLink] as? String == "https://x.org")
        #expect(a[.underlineStyle] != nil)
    }

    @Test func autolinkHasNoMarkupToHide() {
        #expect(markup("<https://x.org>") == ["<", ">"])
    }

    @Test func fencedCodeBlockFencesAreMarkupWithoutNewlines() {
        let text = "a\n\n```swift\nlet x = 1\n```\n\nb"
        #expect(markup(text) == ["```swift", "```"])
        #expect(font(attrs(text, at: "let")).isFixedPitch)
    }

    @Test func setextUnderlineIsMarkupButNewlineIsNot() {
        #expect(markup("Title\n=====\n") == ["====="])
    }

    @Test func loneDashIsNotSetextUnderline() {
        // Typing a bullet under a line of text must not turn that line into a heading.
        for text in ["some text\n-", "some text\n- ", "some text\n-\nmore"] {
            #expect(markup(text) == [], "\(text.debugDescription)")
            #expect(font(attrs(text, at: "some")) == Typography.body, "\(text.debugDescription)")
        }
        #expect(markup("Title\n--\n") == ["--"])
        #expect(font(attrs("Title\n---\n", at: "Title")).pointSize == Typography.headingSize(2))
    }

    @Test func plainTextHasBodyAttributes() {
        let a = attrs("just text", at: "text")
        #expect(font(a) == Typography.body)
        #expect(a[.mdMarkup] == nil)
    }

    @Test func emphasisInsideHeadingKeepsHeadingSize() {
        let f = font(attrs("# A *b*", at: "b"))
        #expect(f.pointSize == Typography.headingSize(1))
        #expect(isItalic(f))
    }
}

/// Checks that markup really takes no space when hidden and full space when revealed.
@Suite struct HidingLayoutTests {
    private func width(_ text: String, revealed: NSRange?) -> CGFloat {
        let storage = NSTextStorage(string: text)
        let lm = HidingLayoutManager()
        storage.addLayoutManager(lm)
        let tc = NSTextContainer(size: NSSize(width: 10_000, height: 1_000))
        tc.lineFragmentPadding = 0
        lm.addTextContainer(tc)
        LivePreviewStyler.apply(LivePreviewStyler.style(text), to: storage)
        lm.setRevealed(revealed ?? NSRange(location: 0, length: 0))
        lm.ensureLayout(for: tc)
        return lm.usedRect(for: tc).width
    }

    @Test func hiddenMarkupHasNoWidth() {
        let plain = width("a bold b", revealed: nil)
        let marked = width("a **bold** b", revealed: nil)
        #expect(abs(plain - marked) < 2.5)  // bold glyphs are a little wider
    }

    @Test func revealedMarkupTakesSpace() {
        let hidden = width("a **bold** b", revealed: nil)
        let shown = width("a **bold** b", revealed: NSRange(location: 0, length: 12))
        #expect(shown > hidden + 10)
    }

    @Test func movingRevealRelaysOutLine() {
        // Laid out once, then revealed and hidden again, as the cursor moves. With a
        // second emoji heading further down (from a user's note), invalidating the line
        // directly left its old layout in place.
        let text = "\n### 📅 TIME MANAGEMENT\nM-W, Th AM:\n- one\n- two\n\n### ⤴️ NEXT\n"
        let ns = text as NSString
        let storage = NSTextStorage(string: text)
        let lm = HidingLayoutManager()
        storage.addLayoutManager(lm)
        let tc = NSTextContainer(size: NSSize(width: 700, height: 1e7))
        lm.addTextContainer(tc)
        LivePreviewStyler.apply(LivePreviewStyler.style(text), to: storage)
        let emoji = ns.range(of: "📅"), line = ns.lineRange(for: emoji)
        func x() -> CGFloat {
            lm.boundingRect(forGlyphRange: lm.glyphRange(forCharacterRange: emoji, actualCharacterRange: nil), in: tc).minX
        }
        lm.setRevealed(NSRange(location: ns.length, length: 0))
        lm.ensureLayout(for: tc)
        let hidden = x()
        lm.setRevealed(line)
        let shown = x()
        #expect(shown > hidden + 20, "hidden \(hidden), revealed \(shown)")
        lm.setRevealed(NSRange(location: ns.length, length: 0))
        #expect(x() == hidden)
    }
}
