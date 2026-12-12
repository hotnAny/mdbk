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

    static var bodyAttributes: [NSAttributedString.Key: Any] {
        [.font: body, .foregroundColor: Palette.text, .paragraphStyle: paragraph]
    }
}
