#!/bin/zsh
# Publish a GitHub release of mdbk built on this Mac.
# Usage: scripts/release.sh 1.0.0
# Needs: clean tree on main, in sync with origin; `gh` logged in.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: scripts/release.sh <version, e.g. 1.0.0>}"
TAG="v$VERSION"

[[ "$(git branch --show-current)" == main ]] || { echo "not on main"; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "working tree not clean"; exit 1; }
git fetch -q origin
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || { echo "main differs from origin/main"; exit 1; }
! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || { echo "tag $TAG exists"; exit 1; }

./scripts/test.sh
MDBK_VERSION="$VERSION" ./scripts/bundle.sh

# Constant asset name, so .../releases/latest/download/mdbk.zip always works.
ZIP=build/mdbk.zip
rm -f "$ZIP"
ditto -c -k --keepParent build/mdbk.app "$ZIP"

git tag -a "$TAG" -m "mdbk $VERSION"
git push -q origin "$TAG"

gh release create "$TAG" "$ZIP" --title "mdbk $VERSION" --notes "$(cat <<NOTES
Apple Silicon Macs, macOS 14 or later.

**Install:** unzip, then drag \`mdbk.app\` to Applications.

**First launch:** the app is not notarized by Apple, so macOS blocks it the first time.
Open System Settings → Privacy & Security, scroll down, and click **Open Anyway** next to mdbk.
Or run once in Terminal: \`xattr -dr com.apple.quarantine /Applications/mdbk.app\`
NOTES
)"
echo "released $TAG"
