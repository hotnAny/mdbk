import AppKit

/// Fonts and paragraph metrics (spec §4).
enum Typography {
    static let bodySize: CGFloat = 15
    static let body = NSFont.systemFont(ofSize: bodySize)
    static let mono = NSFont.monospacedSystemFont(ofSize: bodySize - 1, weight: .regular)
    /// Maximum width of the writing column, about 70 characters of body text.
    static let columnWidth: CGFloat = 680

    static let paragraph: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.35
        return p
    }()

    private static let headingScale: [CGFloat] = [2.0, 1.6, 1.3, 1.15, 1.0, 1.0]

    static func headingSize(_ level: Int) -> CGFloat {
        bodySize * headingScale[min(max(level, 1), 6) - 1]
    }

    private static var fontCache: [String: NSFont] = [:]
    /// The styler runs on the main thread in the app, but tests call it concurrently.
    private static let fontCacheLock = NSLock()

    /// Body or monospaced font with the given traits. Monospaced text is set slightly
    /// smaller so it matches the x-height of SF Pro.
    static func font(size: CGFloat, bold: Bool, italic: Bool, mono: Bool) -> NSFont {
        let key = "\(size)-\(bold)-\(italic)-\(mono)"
        fontCacheLock.lock()
        defer { fontCacheLock.unlock() }
        if let f = fontCache[key] { return f }
        let weight: NSFont.Weight = bold ? .semibold : .regular
        var f = mono ? NSFont.monospacedSystemFont(ofSize: size - 1, weight: weight)
                     : NSFont.systemFont(ofSize: size, weight: weight)
        if italic { f = NSFontManager.shared.convert(f, toHaveTrait: .italicFontMask) }
        fontCache[key] = f
        return f
    }

    static var bodyAttributes: [NSAttributedString.Key: Any] {
        [.font: body, .foregroundColor: Palette.text, .paragraphStyle: paragraph]
    }
}
