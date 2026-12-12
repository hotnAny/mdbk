import AppKit
import Testing
@testable import mdbk

/// (text, kind) pairs for `code` in `language`.
private func tokens(_ code: String, _ language: String) -> [(String, CodeHighlighter.Kind)] {
    let ns = code as NSString
    return CodeHighlighter.tokens(in: ns, range: NSRange(location: 0, length: ns.length), language: language)
        .map { (ns.substring(with: $0.range), $0.kind) }
}

private func strings(_ t: [(String, CodeHighlighter.Kind)], _ kind: CodeHighlighter.Kind) -> [String] {
    t.filter { $0.1 == kind }.map(\.0)
}

@Suite struct HighlighterTests {
    @Test func swift() {
        let t = tokens("let s = \"a \\\" b\" // note\n/* block */ func f() {}", "swift")
        #expect(strings(t, .keyword) == ["let", "func"])
        #expect(strings(t, .string) == ["\"a \\\" b\""])
        #expect(strings(t, .comment) == ["// note", "/* block */"])
    }

    @Test func swiftMultilineString() {
        let t = tokens("let s = \"\"\"\nhi \"there\"\n\"\"\"\nreturn", "swift")
        #expect(strings(t, .string) == ["\"\"\"\nhi \"there\"\n\"\"\""])
        #expect(strings(t, .keyword) == ["let", "return"])
    }

    @Test func python() {
        let t = tokens("def f(x):  # c\n    return 'a' if x else \"\"\"doc\"\"\"", "py")
        #expect(strings(t, .keyword) == ["def", "return", "if", "else"])
        #expect(strings(t, .comment) == ["# c"])
        #expect(strings(t, .string) == ["'a'", "\"\"\"doc\"\"\""])
    }

    @Test func typescriptTemplateString() {
        let t = tokens("const s = `x ${y}`; // c", "ts")
        #expect(strings(t, .keyword) == ["const"])
        #expect(strings(t, .string) == ["`x ${y}`"])
    }

    @Test func shellHashNeedsSpace() {
        let t = tokens("echo $# 'it\\' # real comment", "bash")
        #expect(strings(t, .keyword) == ["echo"])
        #expect(strings(t, .string) == ["'it\\'"])  // no escapes in single quotes
        #expect(strings(t, .comment) == ["# real comment"])
    }

    @Test func json() {
        let t = tokens("{\"a\": true, \"b\": null, \"c\": 1}", "json")
        #expect(strings(t, .string) == ["\"a\"", "\"b\"", "\"c\""])
        #expect(strings(t, .keyword) == ["true", "null"])
    }

    @Test func yaml() {
        let t = tokens("name: mdbk # app\nlist:\n  - item: 'x'\nok: yes", "yaml")
        #expect(strings(t, .keyword) == ["name", "list", "item", "ok", "yes"])
        #expect(strings(t, .comment) == ["# app"])
        #expect(strings(t, .string) == ["'x'"])
    }

    @Test func numbersAreNotKeywords() {
        #expect(tokens("let x = 0x1F + 1e5", "swift").map(\.0) == ["let"])
    }

    @Test func unknownLanguageIsPlain() {
        #expect(tokens("fn main() {}", "rust").isEmpty)
        #expect(CodeHighlighter.spec(for: "") == nil)
    }

    @Test func unterminatedStringStopsAtLineEnd() {
        let t = tokens("let s = \"open\nlet t", "swift")
        #expect(strings(t, .string) == ["\"open"])
        #expect(strings(t, .keyword) == ["let", "let"])
    }

    @Test func styledInsideFencedBlock() {
        let text = "```swift\nlet s = \"hi\" // c\n```\n"
        let storage = NSTextStorage(string: text)
        LivePreviewStyler.apply(LivePreviewStyler.style(text), to: storage)
        let ns = text as NSString
        func at(_ needle: String, _ k: NSAttributedString.Key) -> Any? {
            storage.attribute(k, at: ns.range(of: needle).location, effectiveRange: nil)
        }
        let letFont = at("let", .font) as! NSFont
        #expect(letFont.isFixedPitch && letFont.fontDescriptor.symbolicTraits.contains(.bold))
        #expect(at("\"hi\"", .foregroundColor) as? NSColor == Palette.secondary)
        #expect(at("// c", .foregroundColor) as? NSColor == Palette.secondary)
        // "swift" in the fence is markup, not a keyword.
        #expect(at("swift", .mdMarkup) != nil)
    }
}
