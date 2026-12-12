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
