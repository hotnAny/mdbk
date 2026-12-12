import AppKit

/// Restyles a note after an edit by reparsing only the top-level blocks around it
/// (spec §7: restyle < 8 ms on a 5 000-line note). A full parse of such a note takes
/// about 15 ms, so whole-note restyling cannot meet the target.
///
/// Edits that can change blocks far away fall back to a full restyle: anything that
/// adds or removes a code fence (```, ~~~), and regions whose reparse ends inside an
/// unclosed fence. Reference-style link definitions in other blocks are not seen by
/// a partial parse; such links may show unstyled until the next full restyle.
final class IncrementalStyler {
    /// Line ranges of top-level blocks, in current text coordinates.
    private(set) var blocks: [NSRange] = []
    /// Line ranges of tables, in current text coordinates.
    private(set) var tables: [NSRange] = []
    /// Number of full restyles, for tests.
    private(set) var fullCount = 0
    /// True after an incremental restyle, until the next full one.
    private(set) var needsHeal = false

    func restyleAll(_ storage: NSTextStorage, selection: NSRange?) {
        adopt(LivePreviewStyler.style(storage.string, selection: selection), in: storage)
    }

    /// Applies a full styling of the current text (possibly computed off the main
    /// thread) and resets the block state from it.
    func adopt(_ styled: StyledDocument, in storage: NSTextStorage) {
        LivePreviewStyler.apply(styled, to: storage)
        blocks = styled.blocks
        tables = styled.tables
        fullCount += 1
        needsHeal = false
    }

    /// Call after `storage` changed: `oldRange` of the previous text was replaced by
    /// `newLength` characters. `risky` forces a full restyle.
    func restyleEdit(_ storage: NSTextStorage, oldRange: NSRange, newLength: Int, risky: Bool,
                     selection: NSRange?) {
        let delta = newLength - oldRange.length
        let oldLength = storage.length - delta
        guard !risky, !blocks.isEmpty, oldRange.location >= 0, NSMaxRange(oldRange) <= oldLength else {
            return restyleAll(storage, selection: selection)
        }

        // Blocks touching the edit, widened by one block after and two before: an edit
        // can merge or split neighbours (lazy continuation, setext underlines), and the
        // range end of the block before a changed block can change with it.
        let editEnd = NSMaxRange(oldRange)
        let lo = blocks.firstIndex { NSMaxRange($0) >= oldRange.location } ?? blocks.count
        let hi = blocks.lastIndex { $0.location <= editEnd } ?? -1
        let a = max(0, min(lo, hi) - 2)
        let b = min(blocks.count - 1, max(lo, hi) + 1)
        let ns = storage.string as NSString
        // The region also spans the blank lines up to the neighbouring blocks: cmark
        // gives the last block of a text a different range (no trailing newline) than
        // the same block followed by more lines.
        var start = a == 0 ? 0 : NSMaxRange(blocks[a - 1])
        start = min(start, ns.lineRange(for: NSRange(location: min(oldRange.location, ns.length), length: 0)).location)
        let oldEnd = max(b == blocks.count - 1 ? oldLength : blocks[b + 1].location, editEnd)
        let region = NSRange(location: start, length: oldEnd + delta - start)
        guard region.length >= 0, NSMaxRange(region) <= storage.length else {
            return restyleAll(storage, selection: selection)
        }

        let relSelection = selection.flatMap { sel -> NSRange? in
            let rel = sel.location - start
            return rel >= 0 && rel <= region.length ? NSRange(location: rel, length: min(sel.length, region.length - rel)) : nil
        }
        // cmark's range for the last block of a text depends on what follows it (at
        // the end of a text the final newline is left out; before a blank line it may
        // include it). So parse the region together with the real next block and
        // clip the results back to the region.
        let contextEnd = b + 1 < blocks.count ? NSMaxRange(blocks[b + 1]) + delta : storage.length
        let parsed = NSRange(location: start, length: max(region.length, contextEnd - start))
        var styled = LivePreviewStyler.style(ns.substring(with: parsed), selection: relSelection)
        if styled.openFence, NSMaxRange(parsed) < storage.length {
            return restyleAll(storage, selection: selection)
        }
        styled.blocks = styled.blocks.filter { $0.location < region.length }
            .map { NSIntersectionRange($0, NSRange(location: 0, length: region.length)) }
        styled.tables = styled.tables.filter { $0.location < region.length }
        LivePreviewStyler.apply(styled, to: storage, range: region)

        func shift(_ r: NSRange) -> NSRange { NSRange(location: r.location + delta, length: r.length) }
        func place(_ r: NSRange) -> NSRange { NSRange(location: r.location + start, length: r.length) }
        blocks = blocks.filter { NSMaxRange($0) <= start }
            + styled.blocks.map(place)
            + blocks.filter { $0.location >= oldEnd }.map(shift)
        tables = tables.filter { NSMaxRange($0) <= start }
            + styled.tables.map(place)
            + tables.filter { $0.location >= oldEnd }.map(shift)
        needsHeal = true
    }

    /// Restyles the blocks around `lines` without a text change (e.g. a table switching
    /// between raw and aligned when the cursor enters or leaves it).
    func restyle(_ storage: NSTextStorage, lines: NSRange, selection: NSRange?) {
        restyleEdit(storage, oldRange: lines, newLength: lines.length, risky: false, selection: selection)
    }

    /// True if an edit replacing `deleted` with `inserted` could add or remove a code
    /// fence. `lines` are the old and new text of the edited lines.
    static func isRisky(deleted: String, inserted: String, lines: [String]) -> Bool {
        ([deleted, inserted] + lines).contains { $0.contains("```") || $0.contains("~~~") }
    }
}
