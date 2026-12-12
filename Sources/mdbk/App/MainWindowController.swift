import AppKit

/// One window: sidebar on the left, editor on the right (spec §4). Also routes
/// events between the two panes.
final class MainWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    private let sidebar = SidebarViewController()
    private let editor = EditorViewController()
    private var sidebarItem: NSSplitViewItem!
    private var watcher: FileWatcher?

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
        self.init(window: window)

        let split = NSSplitViewController()
        sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 160
        sidebarItem.maximumThickness = 400
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(NSSplitViewItem(viewController: editor))
        if !Preferences.isTestInstance { split.splitView.autosaveName = "MainSplit" }

        window.contentViewController = split
        // Setting contentViewController resizes the window to the panes' sizes,
        // so the default size and the saved frame are applied afterwards.
        window.setContentSize(NSSize(width: 1000, height: 680))
        if Preferences.isTestInstance {
            window.center()
        } else {
            window.setFrameAutosaveName("MainWindow")
            if !window.setFrameUsingName("MainWindow") { window.center() }
        }
        window.delegate = self

        sidebar.onOpen = { [weak self] in self?.editor.open($0) }
        sidebar.onMoved = { [weak self] in self?.editor.itemMoved(from: $0, to: $1) }
        sidebar.onTrashed = { [weak self] in self?.editor.itemTrashed($0) }
        sidebar.onExpansionChange = { [weak self] urls in
            self?.updateVaultState { $0.expanded = urls }
        }
        editor.onOpenNote = { [weak self] in self?.openFile($0) }
        editor.onFileChange = { [weak self, weak window] url in
            window?.title = url?.deletingPathExtension().lastPathComponent ?? "mdbk"
            if let url { self?.updateVaultState { $0.lastNote = url } }
        }
    }

    // MARK: opening

    /// Opens a folder as the vault, restoring its expanded folders and last note, and
    /// starts watching it for changes on disk.
    func openVault(_ url: URL) {
        let url = url.resolvingSymlinksInPath()
        editor.close()
        sidebar.setRoot(url)
        sidebarItem.isCollapsed = false
        let state = Preferences.state(for: url)
        sidebar.expand(state.expanded)
        if let note = state.lastNote, FileManager.default.fileExists(atPath: note.path) {
            sidebar.reveal(note)
        }
        // Started after the first draw: creating the stream on a large tree took
        // ~110 ms, which delayed launch.
        watcher = nil
        DispatchQueue.main.async { [weak self] in
            guard let self, self.sidebar.root?.url == url else { return }
            self.watcher = FileWatcher(url: url) { [weak self] in
                self?.sidebar.refreshFromDisk()
                self?.editor.reloadIfChangedOnDisk()
            }
        }
    }

    /// Updates the saved state of the open vault (no-op in single-file mode).
    private func updateVaultState(_ change: (inout Preferences.VaultState) -> Void) {
        guard let vault = sidebar.root?.url else { return }
        var state = Preferences.state(for: vault)
        change(&state)
        Preferences.setState(state, for: vault)
    }

    /// Opens a note. If it is inside the open vault it is selected in the tree;
    /// otherwise the sidebar is cleared and hidden (single-file mode).
    func openFile(_ url: URL) {
        let url = url.resolvingSymlinksInPath()
        if let root = sidebar.root, FileStore.url(url, isWithin: root.url) {
            sidebar.reveal(url)
        } else {
            sidebar.setRoot(nil)
            sidebarItem.isCollapsed = true
            watcher = nil
            editor.open(url)
        }
    }

    /// Opens a folder as the vault or a file as a note.
    func open(_ url: URL) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return }
        isDir.boolValue ? openVault(url) : openFile(url)
    }

    func saveNow() { editor.saveNow() }

    // MARK: menu actions (reached through the responder chain)

    @objc func newNote(_ sender: Any?) { sidebar.newNote(nil) }
    @objc func newFolder(_ sender: Any?) { sidebar.newFolder(nil) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(newNote(_:)), #selector(newFolder(_:)): return sidebar.root != nil
        default: return true
        }
    }

    func windowWillClose(_ notification: Notification) { editor.saveNow() }
}
