# mdbk v1 spec

Draft 2026-12-11. Status: approved 2026-12-11.

## 1. Goal

A native macOS app for reading and writing Markdown, either one `.md` file or a folder of
them (the "vault"). It opens a default vault on launch, shows a file tree, and edits notes
with Obsidian-style live preview. It must start quickly and use little memory.

## 2. Decisions taken (from the 2026-12-11 Q&A)

| Topic | Decision | Consequence |
|---|---|---|
| Engine | Most lightweight and fastest → **pure native**: Swift + AppKit + TextKit 1 (`NSTextView`). No WebView. | The app avoids the WebKit content process, which costs roughly 80–150 MB of RAM. Tables and hidden markup must be built by hand, and they are the main schedule risk (§8). |
| Editing | Obsidian live preview: formatted text, raw markup visible only on the line(s) holding the cursor or selection | Needs per-line show/hide of markup glyphs |
| Features | GFM basics: headings, emphasis, strikethrough, inline code, links, block quotes, lists, task checkboxes, tables, fenced code with highlighting, horizontal rules | Images, wikilinks, math are **out** of v1 |
| Navigation | File tree sidebar only | No tabs, quick open or search in v1 |

## 3. Assumptions (change any by editing this section)

- Minimum macOS 14. The machine runs macOS 27.2.
- Built with SwiftPM from the Command Line Tools (no full Xcode installed). A script
  assembles `mdbk.app` and signs it ad hoc.
- For personal use: no App Sandbox, no notarization, no App Store.
- Dark mode follows the system, with black and white swapped.
- Autosave: no Save button and no "unsaved" state.
- One window, holding one vault and one open note.

## 4. Layout and style

```
┌──────────────┬──────────────────────────────────────┐
│ ▸ folder     │                                      │
│ ▾ folder     │   # Heading                          │
│    · note    │                                      │
│    · note ●  │   Body text, max width ~70ch,        │
│ · note       │   centred in the pane.               │
│              │                                      │
│ ＋  ⚙        │                                      │
└──────────────┴──────────────────────────────────────┘
```

- Colours: black, white and three greys only (text, secondary, hairline/background). No
  accent colour. The current file is marked by a grey row background.
- Icons, not words: SF Symbols for folder, file, new note, new folder and settings. Names
  appear only in tooltips.
- The window has a hidden title bar and a full-size content view. The sidebar can collapse
  (⌘\\) and its width is draggable.
- Fonts: SF Pro for text, SF Mono for code. Heading sizes scale 2.0 / 1.6 / 1.3 / 1.15 / 1 / 1.
- Writing pane: a centred column about 70 characters wide, with generous line height (1.5).

## 5. Features

### 5.1 Vault and files
- First launch shows a folder picker. The choice is stored in `UserDefaults` as the
  default vault. Settings (⌘,) can change it.
- File > Open (⌘O) accepts a folder (opened as the vault) or a single `.md` (sidebar
  hidden). Dropping either onto the Dock icon does the same, and so does Finder's
  "Open With".
- Tree: folders first, then names in alphabetical order. Shows `.md` and `.markdown`
  files. Hidden files and folders (e.g. `.git`, `.obsidian`) are skipped.
- Context menu items: New note, New folder, Rename (inline edit), Move to Trash,
  Reveal in Finder.
- FSEvents watches the vault. External changes refresh the tree. If the open file changes
  on disk and has no unsaved edits, it reloads. If it does have unsaved edits, the app
  keeps the local version and writes it out at the next save.
- Saving: 1 s after the last keystroke, and also when switching files, losing focus or
  quitting. Writes are atomic and UTF-8, and keep the file's existing line endings.
- The last opened note and the expanded folders are restored on launch.

### 5.2 Live preview editor
- Parse with **swift-markdown** (Apple's cmark-gfm wrapper, which provides source ranges).
  Reparse after each edit, debounced to one frame, then restyle only the changed block
  range.
- Markup characters (`#`, `**`, `_`, `` ` ``, `~~`, `>`, link `[](url)` syntax) are hidden
  on lines without the cursor. The layout manager hides them as null glyphs, so the
  underlying text never changes.
- On the cursor's line (or every line of a multi-line selection), all markup shows in grey.
- Lists: `-`/`*`/`+` are drawn as `•`, and numbered markers stay visible. Indentation uses
  hanging paragraph indents.
- Task items: `- [ ]` / `- [x]` become a checkbox symbol. Clicking it toggles the source
  text. Done items are shown grey and struck through.
- Links: show only the link text, underlined. ⌘-click opens the URL, or opens the note
  if the target is a relative `.md` path.
- Block quotes: a grey left bar and grey text.
- Horizontal rule: a hairline across the column.
- Fenced code: SF Mono on a light grey background, with the fences hidden off-cursor.
  Highlighting stays in greyscale: keywords bold, strings and comments grey. A small
  built-in tokenizer covers Swift, Python, JS/TS, shell, JSON and YAML. Other languages
  stay plain.
- Tables: off-cursor, pipes and the delimiter row are hidden, columns are aligned with
  per-table tab stops, and the header row is bold. With the cursor inside the table, the
  raw source shows in monospace.
- Keyboard: ⌘B / ⌘I / ⌘K wrap the selection. Return continues a list or task item, and
  Return on an empty item ends the list. Tab / ⇧Tab indent and outdent list items.

## 6. Architecture

```
Package.swift                 SwiftPM, one executable target + test target
Sources/mdbk/
  App/        AppDelegate, MainWindowController, Settings
  Vault/      VaultModel (tree), FileWatcher (FSEvents), FileStore (load/save)
  Sidebar/    SidebarViewController (NSOutlineView)
  Editor/     EditorViewController, MarkdownTextView (NSTextView subclass),
              LivePreviewStyler (AST → attributes), HidingLayoutManager,
              CodeHighlighter, TableLayout
  Style/      Palette, Typography
Tests/mdbkTests/              styler and file-store unit tests
scripts/bundle.sh             build release + assemble mdbk.app + Info.plist + codesign
```

- AppKit throughout. SwiftUI is left out to keep launch and memory low, and because
  TextKit work needs AppKit anyway.
- One dependency: `swift-markdown` (which brings in `cmark-gfm`).

## 7. Performance targets (checked before v1 is called done)

| Metric | Target | How measured |
|---|---|---|
| App bundle size | < 10 MB | `du -sh mdbk.app` |
| Cold launch to editable note | < 300 ms | timestamp log from `main` to first `textDidChange`-ready |
| Idle memory, 1 000-note vault | < 50 MB | Activity Monitor / `footprint` |
| Typing in a 5 000-line note | no visible lag; restyle < 8 ms | signpost timing in styler |

## 8. Risks

1. **Tables in TextKit** are the hardest item. Fallback: off-cursor tables get
   monospace with dimmed pipes and no column alignment.
2. **Reparse cost** on large files. Fallback: reparse only the edited top-level block.
3. **Cursor-line reveal flicker** when moving the caret quickly. Mitigation: restyle only
   the lines the caret left and entered.

## 9. Out of scope for v1

Tabs, quick open, full-text search, wikilinks, images, math, frontmatter folding,
export/print, themes, plugins, sync, iCloud.

## 10. Build order

1. Package, window, and `.app` bundling script → verify: `open mdbk.app` shows an empty
   window.
2. Vault model, sidebar and file load/save → verify: browse a test vault; edits persist
   on disk.
3. Styler for headings, emphasis, code and links, plus hidden markup and cursor reveal →
   verify: unit tests on attribute ranges, plus a manual check.
4. Lists, tasks, quotes, rules and keyboard behaviours.
5. Code highlighting.
6. Tables.
7. FSEvents, restoring state, settings, and the performance pass against §7.
