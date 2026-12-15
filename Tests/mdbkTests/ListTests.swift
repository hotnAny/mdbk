import AppKit
import Testing
@testable import mdbk

@Suite struct ListLineTests {
    @Test func parsesBulletNumberAndTask() {
        #expect(ListLine.parse("- a") == ListLine(indent: "", marker: "-", spacing: " ", task: nil, content: "a"))
        #expect(ListLine.parse("  12. b")?.marker == "12.")
        #expect(ListLine.parse("3) c")?.marker == "3)")
        let t = ListLine.parse("- [x] done")
        #expect(t?.task == "[x] " && t?.content == "done" && t?.prefixLength == 6)
    }

    @Test func rejectsNonItems() {
        #expect(ListLine.parse("text") == nil)
        #expect(ListLine.parse("-text") == nil)
        #expect(ListLine.parse("**bold**") == nil)
    }

    @Test func emptyItemParses() {
        #expect(ListLine.parse("- ")?.content == "")
        #expect(ListLine.parse("-")?.marker == "-")
    }

    @Test func nextPrefix() {
        #expect(ListLine.parse("  * a")?.nextPrefix == "  * ")
        #expect(ListLine.parse("9. a")?.nextPrefix == "10. ")
        #expect(ListLine.parse("1) a")?.nextPrefix == "2) ")
        #expect(ListLine.parse("- [x] a")?.nextPrefix == "- [ ] ")
    }
}

private func styled(_ text: String) -> NSTextStorage {
    let s = NSTextStorage(string: text)
    LivePreviewStyler.apply(LivePreviewStyler.style(text), to: s)
    return s
}

private func attr(_ s: NSTextStorage, _ key: NSAttributedString.Key, at needle: String) -> Any? {
    s.attribute(key, at: (s.string as NSString).range(of: needle).location, effectiveRange: nil)
}

@Suite struct BlockStyleTests {
    @Test func bulletMarker() {
        let s = styled("- apple\n")
        #expect(attr(s, .mdBullet, at: "-") != nil)
        #expect(attr(s, .mdBullet, at: "apple") == nil)
        let p = attr(s, .paragraphStyle, at: "apple") as! NSParagraphStyle
        #expect(p.headIndent > 5)
    }

    @Test func nestedItemIndentsFurther() {
        let s = styled("- a\n    - b\n")
        let outer = attr(s, .paragraphStyle, at: "a") as! NSParagraphStyle
        let inner = attr(s, .paragraphStyle, at: "b") as! NSParagraphStyle
        #expect(inner.headIndent > outer.headIndent)
    }

    @Test func orderedMarkerIsGreyNotBullet() {
        let s = styled("1. one\n")
        #expect(attr(s, .mdBullet, at: "1") == nil)
        #expect(attr(s, .foregroundColor, at: "1") as? NSColor == Palette.secondary)
    }

    @Test func taskBoxAndDoneStyle() {
        let s = styled("- [ ] todo\n- [x] done\n")
        #expect(attr(s, .mdTask, at: "[ ]") as? Bool == false)
        #expect(attr(s, .mdTask, at: "[x]") as? Bool == true)
        #expect(attr(s, .mdMarkup, at: "- [ ]") != nil)  // the "- " before a box
        #expect(attr(s, .strikethroughStyle, at: "done") != nil)
        #expect(attr(s, .strikethroughStyle, at: "todo") == nil)
        #expect(attr(s, .mdBullet, at: "- [ ]") == nil)
    }

    @Test func quoteLevelsAndMarkers() {
        let text = "> one\n> > two\n"
        let s = styled(text)
        #expect(attr(s, .mdQuote, at: "one") as? Int == 1)
        #expect(attr(s, .mdQuote, at: "two") as? Int == 2)
        let ns = text as NSString
        let markup = LivePreviewStyler.style(text).markup.map { ns.substring(with: $0) }
        #expect(markup.contains("> ") && markup.contains("> > "))
        let p = attr(s, .paragraphStyle, at: "two") as! NSParagraphStyle
        #expect(p.headIndent == 32)
    }

    @Test func ruleIsMarkup() {
        let s = styled("a\n\n---\n\nb")
        #expect(attr(s, .mdRule, at: "---") != nil)
        #expect(attr(s, .mdMarkup, at: "---") != nil)
    }
}

/// Editing behaviours on an off-screen text view.
@MainActor @Suite struct EditingTests {
    private func view(_ text: String, caret: Int? = nil, select: NSRange? = nil) -> MarkdownTextView {
        let v = MarkdownTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 400))
        v.string = text
        v.setSelectedRange(select ?? NSRange(location: caret ?? (text as NSString).length, length: 0))
        return v
    }

    @Test func returnContinuesBullet() {
        let v = view("- a")
        v.insertNewline(nil)
        #expect(v.string == "- a\n- ")
        #expect(v.selectedRange().location == 6)
    }

    @Test func returnContinuesNumberAndTask() {
        let v = view("1. a")
        v.insertNewline(nil)
        #expect(v.string == "1. a\n2. ")
        let t = view("- [x] a")
        t.insertNewline(nil)
        #expect(t.string == "- [x] a\n- [ ] ")
    }

    @Test func returnOnEmptyItemEndsList() {
        let v = view("- a\n- ")
        v.insertNewline(nil)
        #expect(v.string == "- a\n")
        #expect(v.selectedRange().location == 4)
    }

    @Test func returnOutsideListIsPlain() {
        let v = view("text")
        v.insertNewline(nil)
        #expect(v.string == "text\n")
    }

    @Test func returnInsideMarkerIsPlain() {
        let v = view("- a", caret: 1)
        v.insertNewline(nil)
        #expect(v.string == "-\n a")
    }

    @Test func tabIndentsAndBacktabOutdents() {
        let v = view("- a", caret: 3)
        v.insertTab(nil)
        #expect(v.string == "    - a")
        #expect(v.selectedRange().location == 7)
        v.insertBacktab(nil)
        #expect(v.string == "- a")
        #expect(v.selectedRange().location == 3)
    }

    @Test func tabIndentsAllSelectedItems() {
        let v = view("- a\n- b\n", select: NSRange(location: 0, length: 7))
        v.insertTab(nil)
        #expect(v.string == "    - a\n    - b\n")
    }

    @Test func tabOutsideListInsertsTab() {
        let v = view("text")
        v.insertTab(nil)
        #expect(v.string == "text\t")
    }

    @Test func boldWrapsAndUnwraps() {
        let v = view("a word b", select: NSRange(location: 2, length: 4))
        v.formatBold(nil)
        #expect(v.string == "a **word** b")
        #expect(v.selectedRange() == NSRange(location: 4, length: 4))
        v.formatBold(nil)
        #expect(v.string == "a word b")
    }

    @Test func linkWrapsSelectionAndSelectsURL() {
        let v = view("see docs", select: NSRange(location: 4, length: 4))
        v.formatLink(nil)
        #expect(v.string == "see [docs](url)")
        #expect((v.string as NSString).substring(with: v.selectedRange()) == "url")
    }

    @Test func toggleTaskFlipsBox() {
        let v = view("- [ ] a")
        v.toggleTask(NSRange(location: 2, length: 3))
        #expect(v.string == "- [x] a")
        v.toggleTask(NSRange(location: 2, length: 3))
        #expect(v.string == "- [ ] a")
    }

    @Test func copyWritesPlainTextOnly() {
        // Rich text carried heading fonts and an emoji encoding other apps misread.
        let text = "### 📅 TIME\n"
        let v = view(text, select: NSRange(location: 4, length: 2))
        LivePreviewStyler.apply(LivePreviewStyler.style(text), to: v.textStorage!)
        let pb = NSPasteboard(name: .init("mdbk.test.copy"))
        defer { pb.releaseGlobally() }
        pb.clearContents()
        #expect(v.writeSelection(to: pb, types: v.writablePasteboardTypes))
        #expect(pb.types?.contains(.rtf) == false && pb.types?.contains(.rtfd) == false, "\(pb.types ?? [])")
        #expect(pb.string(forType: .string) == "📅")
    }

    @Test func editsAreUndoable() {
        let v = view("- a")
        let undo = UndoManager()
        v.allowsUndo = true
        // Off-screen views have no window, so supply an undo manager via the delegate.
        let d = UndoDelegate(undo)
        v.delegate = d
        v.insertNewline(nil)
        #expect(v.string == "- a\n- ")
        undo.undo()
        #expect(v.string == "- a")
        _ = d
    }
}

@MainActor private final class UndoDelegate: NSObject, NSTextViewDelegate {
    let undo: UndoManager
    init(_ u: UndoManager) { undo = u }
    func undoManager(for view: NSTextView) -> UndoManager? { undo }
}
