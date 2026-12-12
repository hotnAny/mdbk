import AppKit

/// Black, white and greys only (spec §4). Each colour flips with light/dark mode.
enum Palette {
    static let background = dynamic(light: .white, dark: .black)
    static let sidebar    = dynamic(light: NSColor(white: 0.96, alpha: 1), dark: NSColor(white: 0.07, alpha: 1))
    static let text       = dynamic(light: NSColor(white: 0.10, alpha: 1), dark: NSColor(white: 0.90, alpha: 1))
    static let secondary  = dynamic(light: NSColor(white: 0.55, alpha: 1), dark: NSColor(white: 0.50, alpha: 1))
    static let codeBackground = dynamic(light: NSColor(white: 0.955, alpha: 1), dark: NSColor(white: 0.11, alpha: 1))
    static let hairline   = dynamic(light: NSColor(white: 0.90, alpha: 1), dark: NSColor(white: 0.18, alpha: 1))

    private static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }
}
