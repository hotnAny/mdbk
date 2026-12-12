import AppKit
import Testing
import Markdown
@testable import mdbk

@Suite struct PerfProbe {
    @Test func restyle5000Lines() {
        let block = "# Heading\n\nSome **bold** and *italic* text with `code` and a [link](https://x.org).\n\n- item one\n- item two\n\n```swift\nlet x = 1\n```\n\n"
        let text = String(repeating: block, count: 5000 / 12)
        let storage = NSTextStorage(string: text)
        let tp = Date()
        _ = Document(parsing: text, options: [])
        print("PERF parse only=\(Int(Date().timeIntervalSince(tp)*1000))ms")
        let tm = Date()
        _ = SourceMap(text)
        print("PERF sourcemap=\(Int(Date().timeIntervalSince(tm)*1000))ms")
        let t0 = Date()
        let styled = LivePreviewStyler.style(text)
        let t1 = Date()
        LivePreviewStyler.apply(styled, to: storage)
        let t2 = Date()
        print("PERF lines=\(text.split(separator: "\n", omittingEmptySubsequences: false).count) parse+walk=\(Int(t1.timeIntervalSince(t0)*1000))ms apply=\(Int(t2.timeIntervalSince(t1)*1000))ms")
    }
}
