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
- Build step 5 done: `CodeHighlighter` (one scanner + per-language spec) for Swift, Python, JS/TS, shell, JSON/JSONC, YAML (keys bold). Keywords bold mono, strings and comments grey; unknown languages plain. 11 new tests, 59 total pass. Known false positive: Swift argument labels that are keywords (`as:`) show bold.
- Incident: my snapshot loops in steps 3–5 ran `defaults write/delete local.mdbk defaultVaultPath`, erasing the user's real vault setting, and `pkill`ed all mdbk processes (SIGTERM skips save-on-quit), including the user's open instance in step 5. Restored the vault to `…/My Drive/.memex` from the open panel's `NSOSPLastRootDirectory` bookmark, with the user's OK. Added `MDBK_VAULT` env override and `scripts/snapshot.sh` (separate `open -n` instance, kills only its own PID).
- Fix after step 5: the test suite crashed intermittently (`NSInvalidArgumentException` in `listItem`'s width cache). The static `prefixWidths` dictionary added in step 4, and `Typography.fontCache`, were mutated from parallel tests. Steps 4 and 5 were committed after runs that passed by luck (step 5's run printed no summary and I didn't notice). Removed `prefixWidths`; `fontCache` now has a lock. 5/5 consecutive runs pass (59 tests).
- Build step 6 done: tables. Off-cursor: inner pipes act as tabs (`.controlCharacter` + `.horizontalTab`) to per-table tab stops from measured column widths; outer pipes and cell padding are zero-width; column alignment (left/center/right) maps to NSTextTab alignment; header bold; delimiter row hidden on a 9 pt line with a hairline. Cursor in a table (selection lines overlap it): the editor restyles and the table shows as raw monospace with grey pipes. 6 table tests (65 total) pass 3/3 serial and 3/3 parallel. The spec's fallback (dimmed pipes, no alignment) was not needed.
- Test pitfalls hit: `range(of: "c")` matched letters inside other cells (twice); `let (_, lm, _) = layout(...)` dropped the text storage, which a layout manager holds weakly, giving timing-dependent garbage. Fixed in the tests; the app code was correct both times.
- Not tested in the running app: the raw/aligned switch when the cursor moves into or out of a table (logic in `textViewDidChangeSelection`).
- `scripts/snapshot.sh` wait raised to 10 s (first launch after rebuild exceeded 4 s).
- Build step 7 done.
  - Incremental restyle (`IncrementalStyler`): reparses the edited top-level blocks plus two before and one after, with the real next block as parse context, then clips results to the region. Fence edits and unclosed fences fall back to a full restyle. One second after typing stops, a full restyle runs off the main thread and replaces the result if the text is unchanged (repairs rare mismatches). Edit in the middle of a 4 577-line note: 0.40 ms median styling (was ~110 ms full).
  - Correctness: typing at line ends (300 random edits) matches a full restyle exactly. Random edits at random positions on garbled Markdown: 5/960 mismatches (0.5%), repaired by the background pass. Causes found and fixed on the way: cmark gives the last block of a text a different range end than the same block followed by more text; setext headings' ranges can run into the next line (blocks overlapped; heading styling spilled).
  - FSEvents watcher (started after the first draw): tree refresh keeps expanded folders and selection; open note reloads if unchanged locally, keeps local text if dirty, ignores a missing file. Verified with an outside edit + new file during a test run.
  - Restore: last note and expanded folders per vault (`vaultState:<path>` in defaults). Verified by snapshot.
  - Settings: ⌘, ("Choose Default Folder…") and a gear button open a folder picker. This replaces the spec's settings window, since the only setting is the default folder.
  - Test instances (MDBK_VAULT set) use the `local.mdbk.test` defaults domain and don't autosave the window frame.
- §7 measurements (2026-12-11, this Mac, warm launch, release build):
  - Bundle 2.1 MB (target < 10 MB) ✓
  - Launch to first displayIfNeeded: small vault 218–257 ms; 1 000-note vault reopening the 4 577-line note 297–302 ms (first run after rebuild ~400–590 ms). Target < 300 ms: met for normal notes, borderline for the big note. ~170 ms is before applicationDidFinishLaunching. Not a true cold launch (no cache purge); excludes first frame commit.
  - Idle memory, 1 000-note vault: 33 MB with a small note open ✓; 53 MB with the 4 577-line note open (over 50).
  - Typing in 5 000-line note: styling 0.40 ms ✓; text layout cost per keystroke not measured.
- Notes over 20 000 characters are styled in the background on open (plain text shows first).

### App icon
- Copied `~/Downloads/folder-icon/icon.icns` to `Resources/AppIcon.icns` (so builds don't depend on Downloads); `scripts/bundle.sh` copies it into the bundle and sets `CFBundleIconFile`. Verified: `NSWorkspace.icon(forFile:)` returns the folder icon for `build/mdbk.app`; signature still verifies. Bundle now 2.5 MB.
- The icon is tan/coloured, unlike the greyscale UI; kept as given.

## 2026-12-14

### Review v1 against spec; decide v1.1
- Review written to `.agent/v1-review.md`: §7 misses are memory with a 4.6k-line note (53 MB vs 50) and launch reopening it (297–302 ms vs 300); typing layout cost and Dock drop / Open With are unverified.
- Decided (user): v1.1 is fixes only, no new features. In: faster full restyle; done-task text alignment; `as:` label highlight. Left in backlog: memory/launch targets, typing-lag measurement, stale-glyph watch, build system.

**Open**
- Hand checks never done in the running app: Dock drop / Finder "Open With", ⌘-click links, table raw/aligned switch on cursor moves, rename and trash.
- Spec §5.2 still says markup is hidden as "null glyphs"; the code uses zero-advance control glyphs.
- Repo pushed to public GitHub (hotnAny/mdbk); `.agent/` notes are public with it.

**Next**
- v1.1 in kanban order: done-task text alignment and `as:` label highlight (small, with tests), then faster full restyle (profile walk and apply on the 4.6k-line note; target well under 110 ms).

### Release v1.0.0
- Decided (user): local `scripts/release.sh` (not CI), ad-hoc signing plus first-launch instructions (not notarized), first version v1.0.0.
- `scripts/release.sh <version>` checks main is clean and pushed, runs tests, builds with the version in Info.plist, zips to a fixed asset name `mdbk.zip`, tags, and runs `gh release create`. README links `releases/latest/download/mdbk.zip`.
- Verified: the public latest link serves the arm64 build (1.0 MB zip, version 1.0.0, signature valid). A quarantined copy is rejected by `spctl`, as expected without notarization. I did not launch the downloaded copy, because it would use your real settings.
- Apple Silicon only: an x86_64 build fails to link under the Command Line Tools (no x86_64 Swift runtime libraries).

### v1.0.0 fails to open on a second Mac (M1 Pro, macOS 27.0.1)
- Symptom: no window. Diagnostics from that Mac: process 62640 stuck at `_dyld_start` in every sample (no mdbk code ran); quarantine `0181;…;Chrome`, which lacks the 0x40 bit seen on approved apps (undocumented, so a hint only); `spctl` rejected; ad-hoc signature intact; no crash reports. Likely Gatekeeper holding an unapproved, unnotarized app, not an mdbk bug.
- The README's `xattr -dr com.apple.quarantine` failed there with "option -r not recognized"; Apple's `/usr/bin/xattr` accepts `-r` here, so a different `xattr` (e.g. pip's) is probably first in that Mac's PATH. Suggested instead: `find /Applications/mdbk.app -exec xattr -d com.apple.quarantine {} \;`.

**Open**
- The user is debugging on the M1 Pro directly; whether clearing quarantine fixes it is not yet confirmed.
- README and release notes still give `xattr -dr` as the fallback and lead with "Open Anyway", which may not release the hold.

**Next**
- Once the user reports the working command, put it first in README and in `scripts/release.sh` notes (use `/usr/bin/xattr` explicitly or the `find` form), then edit the v1.0.0 release notes with `gh release edit`.
- Then v1.1 as in the kanban.

## 2026-12-15

### Fix: bold on a lazy continuation line hid the wrong characters
- Symptom (user screenshot): after deleting an empty bullet, `**Human Factors in AI**` directly under a bullet showed as `**man Factors in AI**`, and the next item lost its bullet.
- Cause: that unindented line continues the list item's paragraph (lazy continuation). cmark reports its inline columns as if the line were indented to the item content, 2 bytes too far right, so markup landed on "Hu" and on the next line's `-`.
- Fix: `SourceMap.correctLazyLines` checks each line's first Text node against the source, finds how far left the text really is, and subtracts that from every column on the line. Test `lazyContinuationLineDelimiters` failed before (`["Hu", "-"]`) and passes now; 71/71 tests pass, 3 runs.
- Cost: perf probe full parse+walk on the 4 577-line note went from ~131 ms to ~150–157 ms (debug build); incremental edit unchanged within noise (1.36 → 1.48 ms, debug). Not checked in the running app.

### Fix: typing "-" under a line of text made it a heading
- Symptom (user screenshot): `some text` turned into a heading as soon as `-` was typed on the next line.
- Cause: CommonMark makes `text\n-` a setext level-2 heading; it stays one after `- ` until the item's first letter.
- Decided (user): ignore a lone `-` underline (optional spaces); `--`, `---`, `===` still make headings. Not chosen: dropping setext headings, cursor-line exception, keeping CommonMark behavior.
- Fix: `Walker.loneDashUnderline` styles such a heading as a plain paragraph with the `-` visible. Test `loneDashIsNotSetextUnderline` failed before and passes; 72/72 tests pass, 3 runs. Not checked in the running app.

**Open**
- Both fixes built into `build/mdbk.app` and launched by the user; on-screen result not yet reported.
- Lazy continuation inside block quotes (`> a\n**b**`) likely had the same offset bug; the fix should cover it but no test.
- Two compiler warnings in release builds: deprecated `CGWindowListCreateImage` (AppDelegate.swift:104), `[weak self]` capture (EditorViewController.swift:239).
- Still open from 2026-12-14: whether clearing quarantine fixes v1.0.0 on the M1 Pro; README `xattr -dr` fallback.

**Next**
- Add a quote lazy-continuation test; then v1.1 in kanban order.

### Fix: copying an emoji pasted as "M" in another app
- Symptom: user selected 📅 in `### 📅 TIME MANAGEMENT` with Shift+arrows (heading line revealed), copied, pasted into another app (not named), got "M".
- Checked: glyph↔character mapping around the emoji is right with markup hidden and revealed; word selection gives {4,2}; the pasteboard string was "📅". The RTF named only HelveticaNeue-Medium and encoded the emoji as `唵7 噑7` (above RTF's signed 16-bit range), so the other app reading RTF is the likely cause. Not reproduced in that app.
- Decided (user): copy and drag write plain Markdown text only; rich paste with fonts is dropped.
- Fix: `MarkdownTextView.writablePasteboardTypes` keeps only the plain-text type (NSTextView lists it as legacy `NSStringPboardType`; `.string` alone made `writeSelection` fail). Test `copyWritesPlainTextOnly` failed before; 73/73 pass, 3 runs. Not checked in the running app.

### Fix: caret and selection out of step with the drawn line after reveal
- Symptom: in `atlas/2026-q4.md`, selecting 📅 in `### 📅 TIME MANAGEMENT` (clicked onto the line, Shift+→) copied "IM"; the user saw the highlight span the widths of invisible "I" and "M" under the emoji. Earlier "M" report was the same bug (plain-text copy, `7b170d1`, kept anyway).
- Cause: `HidingLayoutManager.setRevealed` called `invalidateGlyphs` + `invalidateLayout` on the line. Glyphs came back as normal (`###` drawn) but positions stayed as laid out with `###` hidden, so hit-testing and selection used zero-width `###`. Reproduced off-screen with the note's text; the trigger was a second emoji heading (`### ⤴️ …`) further down. Not root-caused inside AppKit.
- Fix: `setRevealed` reports an attribute edit on the text storage (`edited(.editedAttributes…)`), the same path as a real edit (glyphs, layout, display). Inside an ongoing storage edit it falls back to the old invalidation. Test `movingRevealRelaysOutLine` failed before (hidden 5.0, revealed 5.0); 74/74 pass, 3 runs. Not checked in the running app.
