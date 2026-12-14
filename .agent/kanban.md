# Kanban

## to-do
- v1.1: faster full restyle (4.6k lines ~110 ms)
- v1.1: align done-task text with open-task text
- v1.1: don't bold Swift argument labels like `as:` as keywords

## back-log
- Memory: 53 MB with a 4.6k-line note open (target 50)
- Launch reopening a 4.6k-line note: 297–302 ms (target 300)
- Measure per-keystroke layout cost in a 5k-line note (only the styler is timed)
- Watch for stale-glyph glitch on open (seen once, line 1 unstyled + stray glyphs)
- Revisit `--build-system native` once Swift Build works under CLT
- Intel build: CLT has no x86_64 Swift runtime libs; would need GitHub Actions with Xcode
- Notarization: needs a paid Apple Developer account; releases are ad-hoc signed for now


## done
- Release v1.0.0 on GitHub via scripts/release.sh (2026-12-14)
- Review v1 against spec; decide what goes into v1.1 (2026-12-14; see v1-review.md)
- for app icon: use ~/Downloads/folder-icon/ (2026-12-11)
- Build step 7: incremental restyle, FSEvents, restore state, settings, §7 measurements (2026-12-11)
- Build step 6: tables (2026-12-11)
- Build step 5: greyscale code highlighting (2026-12-11)
- Build step 4: lists, tasks, quotes, rules, list keys, Format menu (2026-12-11)
- Build step 3: live preview for headings, emphasis, code, links (2026-12-11)
- Build step 2: vault, sidebar, file load/save, autosave (2026-12-11)
- Build step 1: package, window, .app bundling (2026-12-11)
- Spec reviewed and approved (2026-12-11)
- Q&A and v1 decisions (2026-12-11)
- Draft spec.md (2026-12-11)
