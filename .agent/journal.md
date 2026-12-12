# Journal

## 2026-12-11

- Q&A on scratch-pad ideas. Decided: pure native (Swift/AppKit/TextKit 1, no WebView) for lowest footprint; Obsidian-style live preview; v1 features = GFM basics; navigation = file tree only.
- Toolchain: Command Line Tools only (no Xcode), Swift 6.4.2, macOS 27.2.1 → build with SwiftPM + bundling script.
- Wrote `spec.md` (v1 spec, awaiting review).
- Spec approved. Build step 1 done: SwiftPM package (`Sources/mdbk/`), AppKit window with hidden title bar, sidebar/editor split (placeholders), code-built menu, greyscale `Palette`, `scripts/bundle.sh` → `build/mdbk.app` (100 KB, ad-hoc signed).
- Swift Build (SwiftPM's default build system) fails under CLT with "Unknown error parsing property list"; the SDK plist lints OK, cause not found. Using `--build-system native` (deprecated) for now.
- Verified: one window at 1000×680, 19 MB footprint. No screenshot possible (no Screen Recording permission for the terminal).
