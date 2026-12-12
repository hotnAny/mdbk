import AppKit

/// Plain-text editor for one note, with autosave (spec §5.1). Live-preview styling
/// arrives in build step 3.
final class EditorViewController: NSViewController, NSTextViewDelegate {
    private(set) var fileURL: URL?
    private var usesCRLF = false
    private var dirty = false
    private var saveTimer: Timer?

    private let scrollView = NSScrollView()
    private let textView = NSTextView()
    private let emptyIcon = NSImageView()

    /// Called after a note is opened or closed, with its URL or nil.
    var onFileChange: ((URL?) -> Void)?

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
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = self
        textView.isEditable = false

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
            textView.textStorage?.setAttributedString(
                NSAttributedString(string: note.text, attributes: Typography.bodyAttributes))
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
        fileURL = nil
        dirty = false
        textView.string = ""
        textView.isEditable = false
        emptyIcon.isHidden = false
        onFileChange?(nil)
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

    // MARK: saving

    func textDidChange(_ notification: Notification) {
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
