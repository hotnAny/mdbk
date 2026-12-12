import AppKit

/// Text view for notes. ⌘-click on a link calls `onOpenLink` with its destination.
final class MarkdownTextView: NSTextView {
    var onOpenLink: ((String) -> Void)?

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), let dest = link(at: event) {
            onOpenLink?(dest)
            return
        }
        super.mouseDown(with: event)
    }

    private func link(at event: NSEvent) -> String? {
        let point = convert(event.locationInWindow, from: nil)
        let index = characterIndexForInsertion(at: point)
        guard let storage = textStorage, index < storage.length else { return nil }
        return storage.attribute(.mdLink, at: index, effectiveRange: nil) as? String
    }
}
