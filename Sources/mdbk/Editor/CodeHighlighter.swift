import Foundation

/// Greyscale syntax highlighting for code blocks (spec §5.2): keywords bold, strings and
/// comments grey. A small scanner covers Swift, Python, JS/TS, shell, JSON and YAML;
/// other languages stay plain.
enum CodeHighlighter {
    enum Kind: Equatable { case keyword, string, comment }

    struct Token: Equatable {
        var range: NSRange
        var kind: Kind
    }

    /// Tokens in `range` of `text`, for the fence's info string `language`.
    static func tokens(in text: NSString, range: NSRange, language: String?) -> [Token] {
        guard let lang = language.flatMap(spec(for:)) else { return [] }
        var scanner = Scanner(text: text, end: NSMaxRange(range), spec: lang)
        scanner.i = range.location
        scanner.run()
        return scanner.tokens
    }

    // MARK: language specs

    struct Spec {
        var keywords: Set<String>
        var lineComment: [String] = []
        var blockComment: (open: String, close: String)?
        var quotes: [unichar] = [0x22]  // "
        /// Triple-quoted strings (`"""`, `'''`).
        var tripleQuotes = false
        /// `#` only starts a comment at line start or after whitespace (shell, YAML).
        var hashNeedsSpace = false
        /// YAML: a `key:` at the start of a line is shown bold.
        var yamlKeys = false
        /// Shell: no escapes inside single quotes.
        var rawSingleQuotes = false
    }

    static func spec(for language: String) -> Spec? {
        let name = language.split(separator: " ").first.map { $0.lowercased() } ?? ""
        switch name {
        case "swift":
            return Spec(keywords: swiftKeywords, lineComment: ["//"], blockComment: ("/*", "*/"),
                        tripleQuotes: true)
        case "python", "py":
            return Spec(keywords: pythonKeywords, lineComment: ["#"], quotes: [0x22, 0x27], tripleQuotes: true)
        case "javascript", "js", "jsx", "typescript", "ts", "tsx", "mjs":
            return Spec(keywords: jsKeywords, lineComment: ["//"], blockComment: ("/*", "*/"),
                        quotes: [0x22, 0x27, 0x60])
        case "bash", "sh", "shell", "zsh", "console":
            return Spec(keywords: shellKeywords, lineComment: ["#"], quotes: [0x22, 0x27],
                        hashNeedsSpace: true, rawSingleQuotes: true)
        case "json", "jsonc":
            return Spec(keywords: ["true", "false", "null"], lineComment: name == "jsonc" ? ["//"] : [])
        case "yaml", "yml":
            return Spec(keywords: ["true", "false", "null", "yes", "no", "on", "off"], lineComment: ["#"],
                        quotes: [0x22, 0x27], hashNeedsSpace: true, yamlKeys: true)
        default:
            return nil
        }
    }

    private static let swiftKeywords: Set<String> = [
        "actor", "any", "as", "associatedtype", "async", "await", "break", "case", "catch", "class",
        "continue", "default", "defer", "deinit", "do", "else", "enum", "extension", "fallthrough",
        "false", "fileprivate", "for", "func", "guard", "if", "import", "in", "init", "inout",
        "internal", "is", "let", "nil", "open", "operator", "private", "protocol", "public",
        "repeat", "rethrows", "return", "self", "Self", "some", "static", "struct", "subscript",
        "super", "switch", "throw", "throws", "true", "try", "typealias", "var", "where", "while",
    ]
    private static let pythonKeywords: Set<String> = [
        "False", "None", "True", "and", "as", "assert", "async", "await", "break", "class",
        "continue", "def", "del", "elif", "else", "except", "finally", "for", "from", "global",
        "if", "import", "in", "is", "lambda", "nonlocal", "not", "or", "pass", "raise", "return",
        "try", "while", "with", "yield", "match", "case", "self",
    ]
    private static let jsKeywords: Set<String> = [
        "async", "await", "break", "case", "catch", "class", "const", "continue", "debugger",
        "default", "delete", "do", "else", "enum", "export", "extends", "false", "finally", "for",
        "from", "function", "if", "implements", "import", "in", "instanceof", "interface", "let",
        "new", "null", "of", "private", "protected", "public", "return", "static", "super",
        "switch", "this", "throw", "true", "try", "type", "typeof", "undefined", "var", "void",
        "while", "with", "yield", "readonly", "as",
    ]
    private static let shellKeywords: Set<String> = [
        "if", "then", "else", "elif", "fi", "for", "in", "do", "done", "while", "until", "case",
        "esac", "function", "return", "local", "export", "set", "unset", "echo", "exit", "source",
    ]

    // MARK: scanner

    private struct Scanner {
        let text: NSString
        let end: Int
        let spec: Spec
        var i = 0
        var tokens: [Token] = []

        init(text: NSString, end: Int, spec: Spec) {
            self.text = text
            self.end = end
            self.spec = spec
        }

        func ch(_ k: Int) -> unichar { k < end ? text.character(at: k) : 0 }
        func starts(_ s: String, at k: Int) -> Bool {
            let n = s.utf16.count
            return k + n <= end && text.substring(with: NSRange(location: k, length: n)) == s
        }
        static func isIdentStart(_ c: unichar) -> Bool {
            (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F
        }
        static func isIdent(_ c: unichar) -> Bool { isIdentStart(c) || (c >= 0x30 && c <= 0x39) }
        func atLineStart(_ k: Int) -> Bool { k == 0 || text.character(at: k - 1) == 0x0A }

        mutating func add(_ from: Int, _ to: Int, _ kind: Kind) {
            if to > from { tokens.append(Token(range: NSRange(location: from, length: to - from), kind: kind)) }
        }

        mutating func run() {
            while i < end {
                let c = ch(i)
                if spec.yamlKeys, atLineStart(i), yamlKey() { continue }
                if let block = spec.blockComment, starts(block.open, at: i) {
                    let start = i
                    i += block.open.utf16.count
                    while i < end, !starts(block.close, at: i) { i += 1 }
                    i = min(end, i + block.close.utf16.count)
                    add(start, i, .comment)
                } else if lineCommentStarts() {
                    let start = i
                    while i < end, ch(i) != 0x0A { i += 1 }
                    add(start, i, .comment)
                } else if spec.quotes.contains(c) {
                    string(quote: c)
                } else if Scanner.isIdentStart(c) {
                    let start = i
                    while i < end, Scanner.isIdent(ch(i)) { i += 1 }
                    if spec.keywords.contains(text.substring(with: NSRange(location: start, length: i - start))) {
                        add(start, i, .keyword)
                    }
                } else if (c >= 0x30 && c <= 0x39) {
                    // Skip numbers whole so "1e5" or "0x1F" don't read as identifiers.
                    while i < end, Scanner.isIdent(ch(i)) || ch(i) == 0x2E { i += 1 }
                } else {
                    i += 1
                }
            }
        }

        func lineCommentStarts() -> Bool {
            for marker in spec.lineComment where starts(marker, at: i) {
                if marker == "#", spec.hashNeedsSpace, !atLineStart(i) {
                    let prev = text.character(at: i - 1)
                    if prev != 0x20 && prev != 0x09 { continue }
                }
                return true
            }
            return false
        }

        mutating func string(quote q: unichar) {
            let start = i
            let triple = spec.tripleQuotes && ch(i + 1) == q && ch(i + 2) == q
            let closeLen = triple ? 3 : 1
            i += closeLen
            let escapes = !(spec.rawSingleQuotes && q == 0x27)
            while i < end {
                let c = ch(i)
                if escapes, c == 0x5C { i += 2; continue }  // backslash
                if !triple, c == 0x0A { break }             // unterminated: stop at line end
                if c == q, !triple || (ch(i + 1) == q && ch(i + 2) == q) {
                    i += closeLen
                    break
                }
                i += 1
            }
            i = min(i, end)
            add(start, i, .string)
        }

        /// `key:` (optionally after `- `) at line start. Returns true if consumed.
        mutating func yamlKey() -> Bool {
            var k = i
            while k < end, ch(k) == 0x20 || ch(k) == 0x2D { k += 1 }  // spaces and "- "
            let keyStart = k
            while k < end, Scanner.isIdent(ch(k)) || ch(k) == 0x2D || ch(k) == 0x2E { k += 1 }
            guard k > keyStart, ch(k) == 0x3A else { return false }  // ':'
            add(keyStart, k, .keyword)
            i = k + 1
            return true
        }
    }
}
