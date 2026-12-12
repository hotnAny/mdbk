import AppKit

/// Builds the menu bar in code, since there is no nib/storyboard.
enum MainMenu {
    static func build() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About mdbk",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Choose Default Folder…", action: #selector(AppDelegate.showSettings(_:)), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide mdbk", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit mdbk", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        add(appMenu, title: "mdbk", to: main)

        let file = NSMenu(title: "File")
        file.addItem(withTitle: "New Note", action: #selector(MainWindowController.newNote(_:)), keyEquivalent: "n")
        file.addItem(withTitle: "New Folder", action: #selector(MainWindowController.newFolder(_:)), keyEquivalent: "N")
        file.addItem(.separator())
        file.addItem(withTitle: "Open…", action: #selector(AppDelegate.openDocument(_:)), keyEquivalent: "o")
        add(file, title: "File", to: main)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        add(edit, title: "Edit", to: main)

        let format = NSMenu(title: "Format")
        format.addItem(withTitle: "Bold", action: #selector(MarkdownTextView.formatBold(_:)), keyEquivalent: "b")
        format.addItem(withTitle: "Italic", action: #selector(MarkdownTextView.formatItalic(_:)), keyEquivalent: "i")
        format.addItem(withTitle: "Link", action: #selector(MarkdownTextView.formatLink(_:)), keyEquivalent: "k")
        add(format, title: "Format", to: main)

        let view = NSMenu(title: "View")
        let toggle = view.addItem(withTitle: "Toggle Sidebar",
                                  action: #selector(NSSplitViewController.toggleSidebar(_:)),
                                  keyEquivalent: "\\")
        toggle.keyEquivalentModifierMask = .command
        add(view, title: "View", to: main)

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        add(window, title: "Window", to: main)
        NSApp.windowsMenu = window

        return main
    }

    private static func add(_ submenu: NSMenu, title: String, to main: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        main.addItem(item)
    }
}
