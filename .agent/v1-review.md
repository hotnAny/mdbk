# v1 review against spec (2026-12-14)

## Spec items met and verified
- §5.1 vault: folder picker, ⌘, default folder, ⌘O, tree order and filtering, context menu,
  FSEvents refresh (snapshot test), atomic UTF-8 save keeping line endings (unit tests),
  restore of last note and expanded folders (snapshot test).
- §5.2 editor: every listed element renders (unit tests plus light/dark snapshots).
- §7: bundle 2.5 MB (< 10); launch 218–257 ms small vault (< 300); 33 MB idle in a
  1,000-note vault (< 50); incremental restyle 0.40 ms median (< 8).

## Spec items not met or not verified
| Item | State | Why |
|---|---|---|
| Memory with a 4,600-line note open | 53 MB, target 50 | not investigated |
| Launch reopening a 4,600-line note | 297–302 ms, target 300 | borderline |
| Typing lag in a 5,000-line note | styler 0.4 ms; layout cost per keystroke unmeasured | needs a signpost in the text view |
| Dock drop, Finder "Open With" | code and Info.plist entries exist; never exercised | needs a hand test |
| Typing, autosave, rename, trash, table raw/aligned switch, ⌘-click | unit-tested logic only | I cannot send input to the app |
| §5.2 says markup is hidden as null glyphs | implementation uses zero-advance control glyphs | spec text is stale |

## Known defects (backlog)
- Full restyle of 4,600 lines takes ~110 ms; runs on open of large notes and 1 s after typing stops, in the background.
- Done-task text sits ~4 px right of open-task text.
- Stale-glyph glitch seen once on open (line 1 unstyled, stray "ld").
- `as:` argument labels highlighted as a keyword in Swift.
- Build uses deprecated `--build-system native`; Swift Build fails under Command Line Tools.

## Out of scope in v1 (spec §9)
Tabs, quick open, full-text search, wikilinks, images, math, frontmatter folding,
export/print, themes, plugins, sync, iCloud.
