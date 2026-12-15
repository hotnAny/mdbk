import AppKit

/// Text view for notes (spec §5.2):
/// - ⌘-click on a link calls `onOpenLink` with its destination.
/// - Click on a task checkbox toggles `[ ]` / `[x]`.
/// - Return continues a list; Return on an empty item ends it.
/// - Tab / ⇧Tab indent and outdent list items.
/// - ⌘B / ⌘I / ⌘K wrap the selection (Format menu).
final class MarkdownTextView: NSTextView {
    var onOpenLink: ((String) -> Void)?

    /// Indent added or removed by Tab / ⇧Tab. Four spaces nest under `-`, `1.` and `10.`.
    static let indentUnit = "    "

    // MARK: mouse

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if event.modifierFlags.contains(.command), let dest = attribute(.mdLink, at: point) as? String {
            onOpenLink?(dest)
            return
        }
        if let box = taskBox(at: point) {
            toggleTask(box)
            return
        }
        super.mouseDown(with: event)
    }

    /// Character index under `point`, if the point is actually over that glyph.
    private func characterIndex(at point: NSPoint) -> Int? {
        guard let lm = layoutManager, let tc = textContainer else { return nil }
        let p = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        var fraction: CGFloat = 0
        let g = lm.glyphIndex(for: p, in: tc, fractionOfDistanceThroughGlyph: &fraction)
        guard g < lm.numberOfGlyphs,
              lm.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: tc).contains(p) else { return nil }
        return lm.characterIndexForGlyph(at: g)
    }

    private func attribute(_ key: NSAttributedString.Key, at point: NSPoint) -> Any? {
        guard let i = characterIndex(at: point), let storage = textStorage, i < storage.length else { return nil }
        return storage.attribute(key, at: i, effectiveRange: nil)
    }

    /// Range of the `[ ]` under `point`.
    private func taskBox(at point: NSPoint) -> NSRange? {
        guard let i = characterIndex(at: point), let storage = textStorage, i < storage.length else { return nil }
        var r = NSRange()
        guard storage.attribute(.mdTask, at: i, longestEffectiveRange: &r,
                                in: NSRange(location: 0, length: storage.length)) != nil else { return nil }
        return r
    }

    /// Flips the character between the brackets.
    func toggleTask(_ box: NSRange) {
        let inner = NSRange(location: box.location + 1, length: 1)
        let current = (string as NSString).substring(with: inner)
        replace(inner, with: current == " " ? "x" : " ", select: selectedRange())
    }

    // MARK: keyboard

    override func insertNewline(_ sender: Any?) {
        let sel = selectedRange()
        let ns = string as NSString
        let line = lineRange(at: sel.location)
        let text = ns.substring(with: line).trimmingCharacters(in: .newlines)
        guard sel.length == 0, !inCodeBlock(line.location), let item = ListLine.parse(text),
              sel.location >= line.location + item.prefixLength
        else { return super.insertNewline(sender) }

        if item.content.trimmingCharacters(in: .whitespaces).isEmpty {
            // Empty item: remove its marker, ending the list.
            replace(NSRange(location: line.location, length: text.utf16.count), with: "",
                    select: NSRange(location: line.location, length: 0))
        } else {
            let insert = "\n" + item.nextPrefix
            replace(sel, with: insert, select: NSRange(location: sel.location + insert.utf16.count, length: 0))
        }
    }

    override func insertTab(_ sender: Any?) {
        if !shiftListLines(outdent: false) { super.insertTab(sender) }
    }

    override func insertBacktab(_ sender: Any?) {
        if !shiftListLines(outdent: true) { super.insertBacktab(sender) }
    }

    /// Indents or outdents every line the selection touches, if the first is a list item.
    /// Returns false (and does nothing) otherwise.
    private func shiftListLines(outdent: Bool) -> Bool {
        let ns = string as NSString
        let sel = selectedRange()
        let lines = ns.lineRange(for: sel)
        let first = ns.substring(with: lineRange(at: lines.location)).trimmingCharacters(in: .newlines)
        guard ListLine.parse(first) != nil, !inCodeBlock(lines.location) else { return false }

        var result = ""
        var firstDelta = 0, totalDelta = 0
        let parts = ns.substring(with: lines).components(separatedBy: "\n")
        for (i, part) in parts.enumerated() {
            var newPart = part
            let isLast = i == parts.count - 1
            if !(isLast && part.isEmpty) {  // the empty tail after a final newline
                if outdent {
                    let spaces = part.prefix(while: { $0 == " " }).count
                    if part.hasPrefix("\t") { newPart = String(part.dropFirst()) }
                    else { newPart = String(part.dropFirst(min(spaces, Self.indentUnit.count))) }
                } else if ListLine.parse(part) != nil {
                    newPart = Self.indentUnit + part
                }
            }
            let delta = newPart.utf16.count - part.utf16.count
            if i == 0 { firstDelta = delta }
            totalDelta += delta
            result += newPart + (isLast ? "" : "\n")
        }
        guard totalDelta != 0 else { return true }
        let newSel: NSRange
        if sel.length == 0 {
            newSel = NSRange(location: max(lines.location, sel.location + firstDelta), length: 0)
        } else {
            newSel = NSRange(location: lines.location, length: lines.length + totalDelta)
        }
        replace(lines, with: result, select: newSel)
        return true
    }

    // MARK: copy

    /// Copy and drag carry the Markdown source as plain text only. The rich-text copy
    /// carried heading fonts, and a paste into another app turned an emoji into "M"
    /// (the plain string was correct, so the RTF is the likely cause).
    /// NSTextView names plain text by its legacy type, so keep its own entry for it.
    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] {
        super.writablePasteboardTypes.filter { $0 == .string || $0.rawValue == "NSStringPboardType" }
    }

    // MARK: Format menu

    @objc func formatBold(_ sender: Any?) { wrapSelection("**") }
    @objc func formatItalic(_ sender: Any?) { wrapSelection("*") }

    /// `[selection](url)` with "url" selected, or `[](url)` with the caret in the brackets.
    @objc func formatLink(_ sender: Any?) {
        let sel = selectedRange()
        let text = (string as NSString).substring(with: sel)
        let insert = "[\(text)](url)"
        let select = text.isEmpty
            ? NSRange(location: sel.location + 1, length: 0)
            : NSRange(location: sel.location + text.utf16.count + 3, length: 3)
        replace(sel, with: insert, select: select)
    }

    /// Wraps the selection in `marker`, or unwraps it if it is already wrapped.
    func wrapSelection(_ marker: String) {
        let ns = string as NSString
        let sel = selectedRange()
        let n = marker.utf16.count
        let before = NSRange(location: sel.location - n, length: n)
        let after = NSRange(location: NSMaxRange(sel), length: n)
        if before.location >= 0, NSMaxRange(after) <= ns.length,
           ns.substring(with: before) == marker, ns.substring(with: after) == marker {
            replace(NSRange(location: before.location, length: sel.length + 2 * n), with: ns.substring(with: sel),
                    select: NSRange(location: before.location, length: sel.length))
        } else {
            replace(sel, with: marker + ns.substring(with: sel) + marker,
                    select: NSRange(location: sel.location + n, length: sel.length))
        }
    }

    // MARK: helpers

    /// Replaces text as one undoable user edit, then sets the selection.
    func replace(_ range: NSRange, with text: String, select: NSRange) {
        guard shouldChangeText(in: range, replacementString: text) else { return }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
        setSelectedRange(select)
    }

    private func lineRange(at location: Int) -> NSRange {
        (string as NSString).lineRange(for: NSRange(location: location, length: 0))
    }

    private func inCodeBlock(_ location: Int) -> Bool {
        guard let storage = textStorage, location < storage.length else { return false }
        return storage.attribute(.mdCodeBlock, at: location, effectiveRange: nil) != nil
    }
}
