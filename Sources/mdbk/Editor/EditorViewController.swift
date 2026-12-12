import AppKit

/// Editor for one note: live-preview styling (spec §5.2) and autosave (spec §5.1).
final class EditorViewController: NSViewController, NSTextViewDelegate {
    private(set) var fileURL: URL?
    private var usesCRLF = false
    private var dirty = false
    private var saveTimer: Timer?

    private let scrollView = NSScrollView()
    private let layoutManager = HidingLayoutManager()
    private let textView: MarkdownTextView
    private let emptyIcon = NSImageView()

    /// Called after a note is opened or closed, with its URL or nil.
    var onFileChange: ((URL?) -> Void)?
    /// Called when a ⌘-clicked link points to another Markdown file.
    var onOpenNote: ((URL) -> Void)?

    init() {
        // Build the TextKit 1 stack by hand so the custom layout manager is used.
        let storage = NSTextStorage()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        layoutManager.addTextContainer(container)
        textView = MarkdownTextView(frame: .zero, textContainer: container)
        layoutManager.allowsNonContiguousLayout = true
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))

        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.drawsBackground = true
        textView.backgroundColor = Palette.background
        textView.insertionPointColor = Palette.text
        textView.selectedTextAttributes = [.backgroundColor: Palette.hairline]
        textView.typingAttributes = Typography.bodyAttributes
        textView.defaultParagraphStyle = Typography.paragraph
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = self
        textView.isEditable = false
        textView.onOpenLink = { [weak self] in self?.openLink($0) }

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        emptyIcon.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: "No note open")
        emptyIcon.symbolConfiguration = .init(pointSize: 48, weight: .ultraLight)
        emptyIcon.contentTintColor = Palette.hairline
        emptyIcon.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(scrollView)
        root.addSubview(emptyIcon)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            emptyIcon.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            emptyIcon.centerYAnchor.constraint(equalTo: root.centerYAnchor),
        ])
        view = root

        NotificationCenter.default.addObserver(self, selector: #selector(saveOnEvent),
                                               name: NSApplication.willResignActiveNotification, object: nil)
    }

    /// Keeps the text in a centred column at most `Typography.columnWidth` wide.
    override func viewDidLayout() {
        super.viewDidLayout()
        let width = scrollView.contentSize.width
        let side = max(24, (width - Typography.columnWidth) / 2)
        if textView.textContainerInset.width != side {
            textView.textContainerInset = NSSize(width: side, height: 48)
        }
    }

    // MARK: open / close

    func open(_ url: URL) {
        let url = url.standardizedFileURL
        if url == fileURL { return }
        saveNow()
        do {
            let note = try FileStore.load(url)
            fileURL = url
            usesCRLF = note.usesCRLF
            dirty = false
            pendingEdit = nil
            editVersion += 1  // drop any background restyle of the previous note
            textView.textStorage?.setAttributedString(
                NSAttributedString(string: note.text, attributes: Typography.bodyAttributes))
            // Large notes appear at once as plain text and are styled from a background
            // parse (a full restyle of a 4 600-line, 52 000-character note takes ~110 ms).
            if note.text.utf16.count > Self.asyncStyleThreshold { styleInBackground() } else { restyle() }
            textView.undoManager?.removeAllActions()
            textView.isEditable = true
            textView.setSelectedRange(NSRange(location: 0, length: 0))
            textView.scrollToBeginningOfDocument(nil)
            emptyIcon.isHidden = true
            view.window?.makeFirstResponder(textView)
            onFileChange?(url)
        } catch {
            presentError(error)
        }
    }

    func close() {
        saveNow()
        clear()
    }

    private func clear() {
        saveTimer?.invalidate()
        healTimer?.invalidate()
        editVersion += 1
        fileURL = nil
        dirty = false
        textView.string = ""
        textView.isEditable = false
        emptyIcon.isHidden = false
        onFileChange?(nil)
    }

    // MARK: changes on disk

    /// Called when something in the vault changed on disk. Reloads the open note if
    /// its file changed and there are no unsaved edits; with unsaved edits the local
    /// text wins and is written at the next save (spec §5.1). A missing file is left
    /// alone (sync tools and atomic saves remove files briefly).
    func reloadIfChangedOnDisk() {
        guard let url = fileURL, !dirty, FileManager.default.fileExists(atPath: url.path),
              let note = try? FileStore.load(url), note.text != textView.string,
              let storage = textView.textStorage else { return }
        let selection = textView.selectedRange()
        let origin = scrollView.contentView.bounds.origin
        usesCRLF = note.usesCRLF
        pendingEdit = nil
        editVersion += 1
        storage.setAttributedString(NSAttributedString(string: note.text, attributes: Typography.bodyAttributes))
        restyle()
        textView.undoManager?.removeAllActions()
        let loc = min(selection.location, storage.length)
        textView.setSelectedRange(NSRange(location: loc, length: min(selection.length, storage.length - loc)))
        scrollView.contentView.scroll(to: origin)
    }

    // MARK: changes made in the sidebar

    /// `old` was renamed or moved to `new`. If the open note is `old` or inside it,
    /// follow it to its new path.
    func itemMoved(from old: URL, to new: URL) {
        guard let current = fileURL, FileStore.url(current, isWithin: old) else { return }
        let suffix = String(current.path.dropFirst(old.standardizedFileURL.path.count))
        fileURL = URL(fileURLWithPath: new.standardizedFileURL.path + suffix)
        onFileChange?(fileURL)
    }

    /// `url` went to the Trash. If the open note was it or inside it, drop the note
    /// without saving, since saving would recreate the file.
    func itemTrashed(_ url: URL) {
        guard let current = fileURL, FileStore.url(current, isWithin: url) else { return }
        clear()
    }

    // MARK: live preview

    /// Restyles the whole note. Called on open and after every text change; changes
    /// made directly to the text storage do not enter the undo stack.
    private func restyle() {
        guard let storage = textView.textStorage else { return }
        styler.restyleAll(storage, selection: selectionLines())
        updateRawTable()
    }

    private let styler = IncrementalStyler()
    /// The table shown as raw source because the selection is in it.
    private var rawTable: NSRange?
    /// The edit announced by `shouldChangeTextIn`, restyled in `textDidChange`.
    private var pendingEdit: (range: NSRange, newLength: Int, risky: Bool)?
    /// Incremented on every text change; a background full restyle is dropped if the
    /// text changed while it ran.
    private var editVersion = 0
    private var healTimer: Timer?

    /// Records an edit so only the blocks around it are restyled afterwards.
    func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?) -> Bool {
        let ns = textView.string as NSString
        let inserted = text ?? ""
        let risky = pendingEdit != nil  // two edits before one textDidChange: restyle all
            || IncrementalStyler.isRisky(deleted: ns.substring(with: range), inserted: inserted,
                                         lines: [ns.substring(with: ns.lineRange(for: range))])
        pendingEdit = (range, inserted.utf16.count, risky)
        return true
    }

    /// After typing pauses, restyle the whole note off the main thread and apply it,
    /// repairing any difference left by incremental restyling (see IncrementalStyler).
    private func scheduleHeal() {
        healTimer?.invalidate()
        healTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.heal() }
        }
    }

    /// Notes longer than this (UTF-16 units) are styled off the main thread on open.
    /// Full styling costs about 2 ms per 1 000 characters, so this caps the
    /// synchronous cost at ~40 ms.
    static let asyncStyleThreshold = 20_000

    private func heal() {
        guard styler.needsHeal else { return }
        styleInBackground()
    }

    /// Full restyle computed off the main thread, applied if the text has not changed.
    private func styleInBackground() {
        guard let storage = textView.textStorage else { return }
        let text = storage.string, lines = selectionLines(), version = editVersion
        DispatchQueue.global(qos: .utility).async {
            let styled = LivePreviewStyler.style(text, selection: lines)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.editVersion == version, let storage = self.textView.textStorage else { return }
                self.styler.adopt(styled, in: storage)
                self.updateRawTable()
            }
        }
    }

    /// Switches tables between raw and aligned to follow the selection.
    private func updateRawTable() {
        guard let storage = textView.textStorage else { return }
        let lines = selectionLines()
        let current = styler.tables.first { LivePreviewStyler.overlaps($0, lines) }
        if current != rawTable {
            for r in [rawTable, current].compactMap({ $0 }) where NSMaxRange(r) <= storage.length {
                styler.restyle(storage, lines: r, selection: lines)
            }
        }
        rawTable = styler.tables.first { LivePreviewStyler.overlaps($0, lines) }
    }

    /// Union of the lines the selection touches.
    private func selectionLines() -> NSRange {
        let ns = textView.string as NSString
        let lines = textView.selectedRanges.map { ns.lineRange(for: $0.rangeValue) }
        return lines.dropFirst().reduce(lines.first ?? NSRange(location: 0, length: 0)) { NSUnionRange($0, $1) }
    }

    /// Reveals markup on the lines the selection touches, and switches a table to raw
    /// source when the selection enters or leaves it.
    func textViewDidChangeSelection(_ notification: Notification) {
        layoutManager.setRevealed(selectionLines())
        // During an edit the table ranges are stale; textDidChange handles it.
        if pendingEdit == nil { updateRawTable() }
    }

    /// ⌘-click: URLs with a scheme open in their default app; relative paths to
    /// Markdown files open as notes.
    private func openLink(_ destination: String) {
        if let url = URL(string: destination), url.scheme != nil {
            NSWorkspace.shared.open(url)
            return
        }
        guard let base = fileURL?.deletingLastPathComponent() else { return }
        let path = destination.removingPercentEncoding ?? destination
        let target = URL(fileURLWithPath: path, relativeTo: base).standardizedFileURL
        if FileStore.isMarkdown(target), FileManager.default.fileExists(atPath: target.path) {
            onOpenNote?(target)
        }
    }

    // MARK: saving

    func textDidChange(_ notification: Notification) {
        if let storage = textView.textStorage, let e = pendingEdit {
            let ns = storage.string as NSString
            let newLines = ns.substring(with: ns.lineRange(for: NSRange(location: e.range.location, length: e.newLength)))
            let risky = e.risky || IncrementalStyler.isRisky(deleted: "", inserted: "", lines: [newLines])
            pendingEdit = nil
            styler.restyleEdit(storage, oldRange: e.range, newLength: e.newLength, risky: risky,
                               selection: selectionLines())
            updateRawTable()
        } else {
            restyle()  // a change that bypassed shouldChangeTextIn
        }
        editVersion += 1
        scheduleHeal()
        dirty = true
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNow() }
        }
    }

    @objc private func saveOnEvent() { saveNow() }

    func saveNow() {
        saveTimer?.invalidate()
        guard dirty, let url = fileURL else { return }
        do {
            try FileStore.save(LoadedNote(text: textView.string, usesCRLF: usesCRLF), to: url)
            dirty = false
        } catch {
            presentError(error)
        }
    }
}
