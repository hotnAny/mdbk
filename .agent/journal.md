# Journal

## 2026-12-11

- Q&A on scratch-pad ideas. Decided: pure native (Swift/AppKit/TextKit 1, no WebView) for lowest footprint; Obsidian-style live preview; v1 features = GFM basics; navigation = file tree only.
- Toolchain: Command Line Tools only (no Xcode), Swift 6.4.2, macOS 27.2.1 → build with SwiftPM + bundling script.
- Wrote `spec.md` (v1 spec, awaiting review).
- Spec approved. Build step 1 done: SwiftPM package (`Sources/mdbk/`), AppKit window with hidden title bar, sidebar/editor split (placeholders), code-built menu, greyscale `Palette`, `scripts/bundle.sh` → `build/mdbk.app` (100 KB, ad-hoc signed).
- Swift Build (SwiftPM's default build system) fails under CLT with "Unknown error parsing property list"; the SDK plist lints OK, cause not found. Using `--build-system native` (deprecated) for now.
- Verified: one window at 1000×680, 19 MB footprint. No screenshot possible (no Screen Recording permission for the terminal).
- Build step 2 done: `FileStore` (load/save with CRLF preserved, atomic UTF-8 writes, listing, unique names, create/rename/trash), `FileNode` tree, sidebar (`NSOutlineView`, grey selection, folder click toggles, context menu, inline rename, new note/folder buttons), plain-text editor with centred 680 pt column and autosave (1 s debounce, on note switch, app deactivate, window close, quit), File menu (New Note ⌘N, New Folder ⇧⌘N, Open ⌘O), first-launch vault picker, Finder/`open` file handling.
- Fixed: launch file opened in single-file mode because the vault was opened after it; `/tmp` vs `/private/tmp` mismatch (now resolve symlinks at entry).
- Tests: `scripts/test.sh` (Swift Testing; native build system needs the CLT framework path passed in). 10/10 pass.
- Snapshots: `MDBK_SNAPSHOT=/path.png [MDBK_APPEARANCE=light|dark]` via `open -a build/mdbk.app --env ...`. `cacheDisplay` misses the sidebar rows, so it uses `CGWindowListCreateImage` (deprecated, warns at build; works without Screen Recording for the app's own window).
- Not tested by me (no input automation): typing + autosave, rename, new note/folder, trash, Esc-cancel rename.
- Build step 3 done: swift-markdown 0.9.0 (+ swift-cmark 0.9.0). `SourceMap` (UTF-8 columns → UTF-16), `LivePreviewStyler` (headings incl. closing `#`s and setext, bold/italic/strike, inline code, links with ⌘-click, fenced/indented code, inline HTML greyed; images left as source), `HidingLayoutManager` (markup → null glyphs except on selection lines; draws code-block backgrounds), `MarkdownTextView` (⌘-click links). 25 unit tests + perf probe pass.
- Perf (release, 4 577-line note): parse+walk 29 ms, apply 33 ms per keystroke, over the 8 ms target; typical short notes are fine. Without an editing batch, apply took 411 ms. Incremental restyle stays in step 7.
- Hidden glyphs at a line start attach to the previous line fragment; a per-character code background painted the blank line above fences. Fixed by drawing the block background in the layout manager.
- Open issue: one snapshot (of 10 completed launches) showed line 1 unstyled with stray "ld" glyphs; not reproduced in 9 later launches. Possibly a launch race with the previous instance (one launch failed with -600), possibly a real stale-glyph bug.
- Build step 4 done: list bullets (glyph substitution), grey ordered markers, hanging indents (nested), task checkboxes (SF Symbols drawn over invisible `[ ]`, click toggles, done = grey + struck), block quotes (grey text, bars per level, `>` hidden), horizontal rules (hairline when hidden), Return continues lists / ends on empty item, Tab/⇧Tab indent by 4 spaces, Format menu ⌘B/⌘I/⌘K. 48 tests pass, including off-screen editing tests with undo.
- Changed hiding mechanism: markup glyphs are now `.controlCharacter` with `.zeroAdvancement` instead of `.null`. Null glyphs at a line start attached to the previous line fragment, which pushed task lines into the hanging indent and shifted block backgrounds by one line.
- Perf regression: walk on the 4 577-line probe went from ~13 ms to ~42 ms (parse 16 ms, apply ~40 ms). Caching prefix widths helped little; a native NSMutableString copy did not help (reverted); `sample` profiling didn't isolate it. Left for step 7.
- Cosmetic: done-task text starts ~4 px right of open-task text (`[x]` wider than `[ ]`).
