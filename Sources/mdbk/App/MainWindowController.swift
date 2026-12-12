import AppKit

/// One window: sidebar on the left, editor on the right (spec §4).
/// Both panes are placeholders until build steps 2 and 3.
final class MainWindowController: NSWindowController {
    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = Palette.background
        window.minSize = NSSize(width: 480, height: 320)

        let split = NSSplitViewController()
        let sidebar = NSSplitViewItem(sidebarWithViewController: PlaceholderViewController(color: Palette.sidebar))
        sidebar.minimumThickness = 160
        sidebar.maximumThickness = 400
        let editor = NSSplitViewItem(viewController: PlaceholderViewController(color: Palette.background))
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(editor)
        split.splitView.autosaveName = "MainSplit"

        window.contentViewController = split
        // Setting contentViewController resizes the window to the panes' sizes,
        // so the default size and the saved frame are applied afterwards.
        window.setContentSize(NSSize(width: 1000, height: 680))
        window.setFrameAutosaveName("MainWindow")
        if !window.setFrameUsingName("MainWindow") { window.center() }
        self.init(window: window)
    }
}

private final class PlaceholderViewController: NSViewController {
    private let color: NSColor
    init(color: NSColor) { self.color = color; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let v = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 400))
        v.wantsLayer = true
        v.layer?.backgroundColor = color.cgColor
        view = v
    }
}
