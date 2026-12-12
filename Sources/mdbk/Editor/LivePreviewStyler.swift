import AppKit
import Markdown

extension NSAttributedString.Key {
    /// Marks Markdown syntax characters (`#`, `**`, `` ` ``, link brackets...). The layout
    /// manager hides them on lines without the cursor.
    static let mdMarkup = NSAttributedString.Key("mdMarkup")
    /// Destination of a Markdown link, opened by ⌘-click.
    static let mdLink = NSAttributedString.Key("mdLink")
    /// Lines of a fenced or indented code block. The layout manager paints one grey
    /// rectangle behind them.
    static let mdCodeBlock = NSAttributedString.Key("mdCodeBlock")
    /// A `-`, `*` or `+` list marker, drawn as a bullet.
    static let mdBullet = NSAttributedString.Key("mdBullet")
    /// The `[ ]` / `[x]` of a task item (value: Bool, checked). Drawn as a checkbox.
    static let mdTask = NSAttributedString.Key("mdTask")
    /// Lines of a block quote (value: Int, nesting depth). Bars are drawn per level.
    static let mdQuote = NSAttributedString.Key("mdQuote")
    /// A thematic break (`---`). Drawn as a hairline when hidden.
    static let mdRule = NSAttributedString.Key("mdRule")
}

/// Attributes to add over a range. Later runs override earlier ones.
struct StyleRun {
    var range: NSRange
    var attributes: [NSAttributedString.Key: Any]
}

/// Result of styling a document: attribute runs plus the ranges that are markup.
struct StyledDocument {
    var runs: [StyleRun] = []
    var markup: [NSRange] = []
}

/// Parses Markdown and works out the live-preview attributes (spec §5.2).
/// Pure function of the text, so it can be unit-tested without a view.
enum LivePreviewStyler {
    static func style(_ text: String) -> StyledDocument {
        let doc = Document(parsing: text, options: [])
        var walker = Walker(map: SourceMap(text), ns: text as NSString)
        walker.visit(doc)
        return walker.out
    }

    /// Applies a styled document to a text storage: resets everything to body text,
    /// then adds the runs and markup flags.
    static func apply(_ styled: StyledDocument, to storage: NSTextStorage) {
        // One editing batch: without it each addAttributes call triggers its own
        // processing pass (measured 411 ms vs 33 ms on a 4 600-line note).
        storage.beginEditing()
        defer { storage.endEditing() }
        let all = NSRange(location: 0, length: storage.length)
        storage.setAttributes(Typography.bodyAttributes, range: all)
        for run in styled.runs where NSMaxRange(run.range) <= storage.length {
            storage.addAttributes(run.attributes, range: run.range)
        }
        for r in styled.markup where NSMaxRange(r) <= storage.length {
            storage.addAttributes([.mdMarkup: true, .foregroundColor: Palette.secondary], range: r)
        }
    }
}

private struct Context {
    var headingLevel = 0
    var quoteLevel = 0
    var bold = false
    var italic = false
    var strike = false
    var code = false
    var link: String?
}

private struct Walker {
    let map: SourceMap
    let ns: NSString
    var out = StyledDocument()
    var ctx = Context()

    init(map: SourceMap, ns: NSString) {
        self.map = map
        self.ns = ns
    }

    mutating func visit(_ node: Markup) {
        let saved = ctx
        defer { ctx = saved }

        switch node {
        case let h as Heading:
            ctx.headingLevel = h.level
            styleWhole(h, paragraph: true)
            delimiters(h)
            closingHashes(h)
        case is Strong:
            ctx.bold = true
            styleWhole(node)
            delimiters(node)
        case is Emphasis:
            ctx.italic = true
            styleWhole(node)
            delimiters(node)
        case is Strikethrough:
            ctx.strike = true
            styleWhole(node)
            delimiters(node)
        case let link as Link:
            ctx.link = link.destination ?? ""
            styleWhole(node)
            delimiters(node)
        case let code as InlineCode:
            ctx.code = true
            styleWhole(node)
            codeDelimiters(code)
            return
        case let block as CodeBlock:
            codeBlock(block)
            return
        case is InlineHTML, is HTMLBlock:
            if let r = range(node) { out.runs.append(StyleRun(range: r, attributes: [.foregroundColor: Palette.secondary])) }
            return
        case is Image:
            return  // shown as plain source in v1
        case let item as ListItem:
            listItem(item)
        case let quote as BlockQuote:
            ctx.quoteLevel += 1
            blockQuote(quote)
        case is ThematicBreak:
            if let r = range(node) {
                out.runs.append(StyleRun(range: r, attributes: [.mdRule: true]))
                addMarkup(r)
            }
            return
        default:
            break
        }
        for child in node.children { visit(child) }
    }

    private func range(_ node: Markup) -> NSRange? {
        node.range.map(map.range)
    }

    /// Adds the current context's attributes over the node's whole range. Children
    /// visited afterwards override them, so delimiters keep the enclosing style.
    private mutating func styleWhole(_ node: Markup, paragraph: Bool = false) {
        guard let r = range(node) else { return }
        var attrs = attributes()
        if paragraph, ctx.headingLevel > 0 {
            let p = Typography.paragraph.mutableCopy() as! NSMutableParagraphStyle
            p.paragraphSpacingBefore = Typography.headingSize(ctx.headingLevel) * 0.5
            attrs[.paragraphStyle] = p
        }
        out.runs.append(StyleRun(range: r, attributes: attrs))
    }

    private func attributes() -> [NSAttributedString.Key: Any] {
        let size = ctx.headingLevel > 0 ? Typography.headingSize(ctx.headingLevel) : Typography.bodySize
        var a: [NSAttributedString.Key: Any] = [
            .font: Typography.font(size: size, bold: ctx.bold || ctx.headingLevel > 0,
                                   italic: ctx.italic, mono: ctx.code),
        ]
        if ctx.strike { a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if ctx.code { a[.backgroundColor] = Palette.codeBackground }
        if let dest = ctx.link {
            a[.underlineStyle] = NSUnderlineStyle.single.rawValue
            a[.underlineColor] = Palette.secondary
            a[.mdLink] = dest
        }
        return a
    }

    /// Markup before the first child and after the last child, e.g. `**` … `**`,
    /// `# ` … , `[` … `](url)`. Nodes without children keep their source visible.
    private mutating func delimiters(_ node: Markup) {
        guard let whole = range(node),
              let first = node.children.first(where: { $0.range != nil }).flatMap(range),
              let last = node.children.reversed().first(where: { $0.range != nil }).flatMap(range)
        else { return }
        addMarkup(NSRange(location: whole.location, length: first.location - whole.location))
        addMarkup(NSRange(location: NSMaxRange(last), length: NSMaxRange(whole) - NSMaxRange(last)))
    }

    /// cmark ends an ATX heading's range at its last child, leaving optional closing
    /// hashes (`## Title ##`) outside it. Mark them if the rest of the line is only
    /// spaces and `#`.
    private mutating func closingHashes(_ h: Heading) {
        guard let r = range(h), NSMaxRange(r) < ns.length else { return }
        let line = ns.lineRange(for: NSRange(location: NSMaxRange(r), length: 0))
        var end = NSMaxRange(line)
        if end > 0, ns.character(at: end - 1) == 0x0A { end -= 1 }
        let tail = NSRange(location: NSMaxRange(r), length: end - NSMaxRange(r))
        let text = ns.substring(with: tail)
        guard text.contains("#"), text.allSatisfy({ $0 == "#" || $0 == " " || $0 == "\t" }) else { return }
        out.runs.append(StyleRun(range: tail, attributes: attributes()))
        addMarkup(tail)
    }

    /// Width of one quote level: the bar plus the gap before the text.
    static let quoteIndent: CGFloat = 16

    /// Paragraph style with hanging indent `head`, offset by enclosing quote levels.
    private func indentStyle(firstLine: CGFloat, head: CGFloat) -> NSParagraphStyle {
        let base = CGFloat(ctx.quoteLevel) * Walker.quoteIndent
        let p = Typography.paragraph.mutableCopy() as! NSMutableParagraphStyle
        p.firstLineHeadIndent = base + firstLine
        p.headIndent = base + head
        return p
    }

    /// List items: bullet glyph for `-*+`, grey numbers, checkbox for tasks, and a
    /// hanging indent so wrapped lines align with the item text.
    private mutating func listItem(_ item: ListItem) {
        guard let whole = range(item) else { return }
        let contentStart = item.children.first(where: { $0.range != nil }).flatMap(range)?.location
            ?? NSMaxRange(ns.lineRange(for: NSRange(location: whole.location, length: 0)))
        let markerRange = NSRange(location: whole.location, length: max(0, contentStart - whole.location))
        let marker = ns.substring(with: markerRange)
        let lineStart = ns.lineRange(for: NSRange(location: whole.location, length: 0)).location
        let leading = ns.substring(with: NSRange(location: lineStart, length: whole.location - lineStart))
        func width(_ s: String) -> CGFloat {
            if let w = Walker.prefixWidths[s] { return w }
            let w = (s as NSString).size(withAttributes: [.font: Typography.body]).width
            Walker.prefixWidths[s] = w
            return w
        }

        // Visible prefix: for tasks the "- " is hidden off-cursor, so measure without it.
        var visiblePrefix = marker
        if let box = item.checkbox {
            let boxStart = (marker as NSString).range(of: "[")
            if boxStart.location != NSNotFound {
                let boxRange = NSRange(location: markerRange.location + boxStart.location, length: 3)
                addMarkup(NSRange(location: markerRange.location, length: boxStart.location))
                out.runs.append(StyleRun(range: boxRange, attributes: [
                    .mdTask: box == .checked, .foregroundColor: NSColor.clear,
                ]))
                visiblePrefix = String(marker.dropFirst(boxStart.location))
                if box == .checked {
                    let body = NSRange(location: contentStart, length: NSMaxRange(whole) - contentStart)
                    out.runs.append(StyleRun(range: body, attributes: [
                        .foregroundColor: Palette.secondary,
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    ]))
                }
            }
        } else if item.parent is UnorderedList {
            if let i = marker.firstIndex(where: { "-*+".contains($0) }) {
                let at = markerRange.location + marker.utf16.distance(from: marker.startIndex, to: i)
                out.runs.append(StyleRun(range: NSRange(location: at, length: 1), attributes: [.mdBullet: true]))
            }
        } else {
            out.runs.append(StyleRun(range: markerRange, attributes: [.foregroundColor: Palette.secondary]))
        }

        // Parents are visited before children, so a nested item's indent overrides this.
        let style = indentStyle(firstLine: 0, head: width(leading + visiblePrefix))
        out.runs.append(StyleRun(range: ns.lineRange(for: whole), attributes: [.paragraphStyle: style]))
    }

    /// Block quotes: grey text, `>` markers as markup, indent per level. The bars are
    /// drawn by HidingLayoutManager from `.mdQuote`.
    private mutating func blockQuote(_ quote: BlockQuote) {
        guard let r = range(quote) else { return }
        let lines = ns.lineRange(for: r)
        out.runs.append(StyleRun(range: lines, attributes: [
            .mdQuote: ctx.quoteLevel,
            .foregroundColor: Palette.secondary,
            .paragraphStyle: indentStyle(firstLine: 0, head: 0),
        ]))
        for m in Walker.quoteMarker.matches(in: ns as String, range: lines) { addMarkup(m.range) }
    }

    /// Measured widths of list prefixes ("- ", "  1. ", ...). Text measurement was the
    /// largest cost of styling long lists, and prefixes repeat.
    private static var prefixWidths: [String: CGFloat] = [:]

    private static let quoteMarker = try! NSRegularExpression(
        pattern: #"^[ ]{0,3}(?:>[ ]?)+"#, options: [.anchorsMatchLines])

    /// Backtick runs at both ends of an inline code span.
    private mutating func codeDelimiters(_ code: InlineCode) {
        guard let r = range(code), r.length > 0 else { return }
        let s = ns.substring(with: r)
        let n = s.prefix(while: { $0 == "`" }).count
        guard n > 0, r.length >= 2 * n else { return }
        addMarkup(NSRange(location: r.location, length: n))
        addMarkup(NSRange(location: NSMaxRange(r) - n, length: n))
    }

    /// Code blocks: monospaced on a grey background. Fence lines of fenced blocks are
    /// markup, so they disappear off-cursor (the empty line stays as padding).
    /// The background is drawn by HidingLayoutManager as one rectangle per block rather
    /// than with `.backgroundColor`, which would leave gaps between lines.
    private mutating func codeBlock(_ block: CodeBlock) {
        guard var r = range(block) else { return }
        // Extend to whole lines so the background covers the fence lines fully.
        r = ns.lineRange(for: r)
        out.runs.append(StyleRun(range: r, attributes: [
            .font: Typography.font(size: Typography.bodySize, bold: false, italic: false, mono: true),
            .mdCodeBlock: true,
        ]))
        let firstLine = ns.lineRange(for: NSRange(location: r.location, length: 0))
        let firstText = ns.substring(with: firstLine).trimmingCharacters(in: .whitespaces)
        var content = r
        if firstText.hasPrefix("```") || firstText.hasPrefix("~~~") {
            addMarkup(firstLine)
            content = NSRange(location: NSMaxRange(firstLine), length: NSMaxRange(r) - NSMaxRange(firstLine))
            let lastStart = max(r.location, NSMaxRange(r) - 1)
            let lastLine = ns.lineRange(for: NSRange(location: lastStart, length: 0))
            if lastLine.location != firstLine.location {
                let lastText = ns.substring(with: lastLine).trimmingCharacters(in: .whitespacesAndNewlines)
                if lastText.hasPrefix("```") || lastText.hasPrefix("~~~") {
                    addMarkup(lastLine)
                    content.length = max(0, lastLine.location - content.location)
                }
            }
        }
        highlight(content, language: block.language)
    }

    /// Greyscale highlighting: keywords bold, strings and comments grey.
    private mutating func highlight(_ content: NSRange, language: String?) {
        let bold = Typography.font(size: Typography.bodySize, bold: true, italic: false, mono: true)
        for token in CodeHighlighter.tokens(in: ns, range: content, language: language) {
            let attrs: [NSAttributedString.Key: Any] = token.kind == .keyword
                ? [.font: bold] : [.foregroundColor: Palette.secondary]
            out.runs.append(StyleRun(range: token.range, attributes: attrs))
        }
    }

    /// Records a markup range, leaving out newline characters so that hiding markup
    /// never joins two lines.
    private mutating func addMarkup(_ r: NSRange) {
        guard r.length > 0, r.location >= 0, NSMaxRange(r) <= ns.length else { return }
        var start = r.location
        for i in r.location..<NSMaxRange(r) where ns.character(at: i) == 0x0A {
            if i > start { out.markup.append(NSRange(location: start, length: i - start)) }
            start = i + 1
        }
        if NSMaxRange(r) > start { out.markup.append(NSRange(location: start, length: NSMaxRange(r) - start)) }
    }
}
