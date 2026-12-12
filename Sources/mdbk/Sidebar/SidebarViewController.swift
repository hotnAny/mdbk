import AppKit

/// File tree of the vault (spec §5.1).
final class SidebarViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate,
    NSMenuDelegate, NSTextFieldDelegate
{
    private(set) var root: FileNode?

    var onOpen: ((URL) -> Void)?
    var onMoved: ((URL, URL) -> Void)?
    var onTrashed: ((URL) -> Void)?
    /// Called when folders are expanded or collapsed, with all expanded folder URLs.
    var onExpansionChange: (([URL]) -> Void)?
    /// Set while the tree is rebuilt, so restoring the selection does not reopen a note.
    private var suppressOpen = false

    private let outline = NSOutlineView()
    private let scrollView = NSScrollView()
    /// Node being renamed and its name before editing began.
    private var renaming: (node: FileNode, original: String)?

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 400))

        let column = NSTableColumn(identifier: .init("name"))
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .sourceList
        outline.backgroundColor = .clear
        outline.indentationPerLevel = 14
        outline.dataSource = self
        outline.delegate = self
        outline.target = self
        outline.action = #selector(rowClicked)
        let menu = NSMenu()
        menu.delegate = self
        outline.menu = menu

        scrollView.documentView = outline
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let settings = iconButton("gearshape", tip: "Choose default folder", action: #selector(AppDelegate.showSettings(_:)))
        settings.target = nil  // goes up the responder chain to the app delegate
        let bar = NSStackView(views: [
            iconButton("square.and.pencil", tip: "New note", action: #selector(newNote(_:))),
            iconButton("folder.badge.plus", tip: "New folder", action: #selector(newFolder(_:))),
            settings,
        ])
        bar.spacing = 12
        bar.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(scrollView)
        root.addSubview(bar)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -6),
            bar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
            bar.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -10),
        ])
        view = root
    }

    private func iconButton(_ symbol: String, tip: String, action: Selector) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: tip)!,
                         target: self, action: action)
        b.isBordered = false
        b.contentTintColor = Palette.secondary
        b.toolTip = tip
        return b
    }

    // MARK: public

    func setRoot(_ url: URL?) {
        root = url.map { FileNode(url: $0, isDirectory: true) }
        outline.reloadData()
    }

    /// Expands the folders above `url` and selects its row, which opens it.
    func reveal(_ url: URL) {
        guard let node = root?.find(url) else { return }
        var chain: [FileNode] = []
        var p = node.parent
        while let n = p, n !== root { chain.insert(n, at: 0); p = n.parent }
        chain.forEach { outline.expandItem($0) }
        let row = outline.row(forItem: node)
        if row >= 0 {
            outline.selectRowIndexes([row], byExtendingSelection: false)
            outline.scrollRowToVisible(row)
        }
    }

    /// URLs of expanded folders, outermost first.
    var expandedURLs: [URL] {
        (0..<outline.numberOfRows).compactMap { row in
            guard let n = outline.item(atRow: row) as? FileNode, n.isDirectory, outline.isItemExpanded(n) else { return nil }
            return n.url
        }
    }

    /// Expands the given folders (parents before children).
    func expand(_ urls: [URL]) {
        for url in urls.sorted(by: { $0.path.count < $1.path.count }) {
            if let n = root?.find(url), n !== root { outline.expandItem(n) }
        }
    }

    /// Re-reads the vault after a change on disk, keeping expanded folders and the
    /// selected row. Skipped while a name is being edited.
    func refreshFromDisk() {
        guard let root, renaming == nil else { return }
        let expanded = expandedURLs
        let selected = (outline.item(atRow: outline.selectedRow) as? FileNode)?.url
        root.refreshLoaded()
        suppressOpen = true
        defer { suppressOpen = false }
        outline.reloadData()
        expand(expanded)
        if let selected, let n = root.find(selected) {
            let row = outline.row(forItem: n)
            if row >= 0 { outline.selectRowIndexes([row], byExtendingSelection: false) }
        }
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        if !suppressOpen { onExpansionChange?(expandedURLs) }
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        if !suppressOpen { onExpansionChange?(expandedURLs) }
    }

    // MARK: data source

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        node(item)?.children.count ?? 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        node(item)!.children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as! FileNode).isDirectory
    }

    private func node(_ item: Any?) -> FileNode? {
        item == nil ? root : item as? FileNode
    }

    // MARK: delegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        let node = item as! FileNode
        let id = NSUserInterfaceItemIdentifier("cell")
        let cell = outlineView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? makeCell(id)
        cell.textField?.stringValue = node.displayName
        cell.imageView?.image = NSImage(systemSymbolName: node.isDirectory ? "folder" : "doc.text",
                                        accessibilityDescription: nil)
        return cell
    }

    private func makeCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = id
        let icon = NSImageView()
        icon.contentTintColor = Palette.secondary
        icon.symbolConfiguration = .init(pointSize: 12, weight: .regular)
        let label = NSTextField(labelWithString: "")
        label.textColor = Palette.text
        label.lineBreakMode = .byTruncatingMiddle
        label.delegate = self
        for v in [icon, label] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(v)
        }
        cell.imageView = icon
        cell.textField = label
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        GreyRowView()
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !suppressOpen, let node = outline.item(atRow: outline.selectedRow) as? FileNode, !node.isDirectory else { return }
        onOpen?(node.url)
    }

    /// A click on a folder row opens or closes it.
    @objc private func rowClicked() {
        guard let node = outline.item(atRow: outline.clickedRow) as? FileNode, node.isDirectory else { return }
        outline.isItemExpanded(node) ? outline.collapseItem(node) : outline.expandItem(node)
    }

    // MARK: actions

    /// Folder that new items go into: the clicked or selected folder, the folder of the
    /// clicked or selected note, or the vault root.
    private func targetFolder(clicked: Bool) -> FileNode? {
        let row = clicked ? outline.clickedRow : outline.selectedRow
        guard let node = outline.item(atRow: row) as? FileNode else { return root }
        return node.isDirectory ? node : (node.parent ?? root)
    }

    @objc func newNote(_ sender: Any?) {
        create(in: targetFolder(clicked: sender is NSMenuItem)) { try FileStore.createNote(in: $0) }
    }

    @objc func newFolder(_ sender: Any?) {
        create(in: targetFolder(clicked: sender is NSMenuItem)) { try FileStore.createFolder(in: $0) }
    }

    private func create(in folder: FileNode?, _ make: (URL) throws -> URL) {
        guard let folder else { return }
        do {
            let url = try make(folder.url)
            reload(folder)
            if folder !== root { outline.expandItem(folder) }
            reveal(url)
            if let node = root?.find(url) { beginRename(node) }
        } catch {
            presentError(error)
        }
    }

    @objc private func renameClicked(_ sender: Any?) {
        guard let node = outline.item(atRow: outline.clickedRow) as? FileNode else { return }
        beginRename(node)
    }

    @objc private func trashClicked(_ sender: Any?) {
        guard let node = outline.item(atRow: outline.clickedRow) as? FileNode else { return }
        do {
            try FileStore.trash(node.url)
            onTrashed?(node.url)
            reload(node.parent)
        } catch {
            presentError(error)
        }
    }

    @objc private func revealClicked(_ sender: Any?) {
        guard let node = outline.item(atRow: outline.clickedRow) as? FileNode else { return }
        NSWorkspace.shared.activateFileViewerSelecting([node.url])
    }

    private func reload(_ folder: FileNode?) {
        guard let folder = folder ?? root else { return }
        folder.refresh()
        outline.reloadItem(folder === root ? nil : folder, reloadChildren: true)
    }

    // MARK: context menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard root != nil else { return }
        menu.addItem(withTitle: "New Note", action: #selector(newNote(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: "New Folder", action: #selector(newFolder(_:)), keyEquivalent: "").target = self
        guard outline.clickedRow >= 0 else { return }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Rename", action: #selector(renameClicked(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Reveal in Finder", action: #selector(revealClicked(_:)), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Move to Trash", action: #selector(trashClicked(_:)), keyEquivalent: "").target = self
    }

    // MARK: inline rename

    private func beginRename(_ node: FileNode) {
        let row = outline.row(forItem: node)
        guard row >= 0, let cell = outline.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView,
              let field = cell.textField else { return }
        renaming = (node, node.displayName)
        field.isEditable = true
        view.window?.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
    }

    /// Esc restores the old name before editing ends.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.cancelOperation(_:)), let r = renaming else { return false }
        textView.string = r.original
        control.stringValue = r.original
        view.window?.makeFirstResponder(outline)
        return true
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let field = obj.object as? NSTextField, let (node, original) = renaming else { return }
        renaming = nil
        field.isEditable = false
        let typed = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty, typed != original, !typed.contains("/") else {
            field.stringValue = original
            return
        }
        // Notes keep their extension; the user edits only the visible base name.
        let newName = node.isDirectory || node.url.pathExtension.isEmpty
            ? typed : typed + "." + node.url.pathExtension
        do {
            let newURL = try FileStore.rename(node.url, to: newName)
            onMoved?(node.url, newURL)
            reload(node.parent)
            reveal(newURL)
        } catch {
            field.stringValue = original
            presentError(error)
        }
    }
}

/// Selected rows get a grey background instead of the accent colour (spec §4).
private final class GreyRowView: NSTableRowView {
    override var isEmphasized: Bool { get { false } set {} }

    override func drawSelection(in dirtyRect: NSRect) {
        Palette.hairline.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 6, dy: 1), xRadius: 5, yRadius: 5).fill()
    }
}
