# mdbk

A small native macOS app for reading and writing Markdown notes in a folder.
Notes render as you type, Obsidian-style: formatting symbols show only on the line
the cursor is on. Greyscale interface, file tree sidebar, autosave.

## Download

[**mdbk.zip** (latest release)](https://github.com/hotnAny/mdbk/releases/latest/download/mdbk.zip)
— Apple Silicon Macs, macOS 14 or later.

1. Unzip and drag `mdbk.app` to Applications.
2. mdbk is not notarized by Apple, so macOS blocks the first launch. Open
   System Settings → Privacy & Security, scroll down, and click **Open Anyway**
   next to mdbk. Or run once in Terminal:
   `xattr -dr com.apple.quarantine /Applications/mdbk.app`
3. On first launch, pick the folder of notes to open by default (⌘, changes it).

## Build from source

Needs Swift 6 (Xcode or the Command Line Tools).

```sh
scripts/bundle.sh      # builds build/mdbk.app
scripts/test.sh        # runs the tests
scripts/release.sh 1.0.0   # maintainers: tag and publish a GitHub release
```
