#!/bin/zsh
# Run unit tests. Under Command Line Tools the native build system does not find
# Swift Testing on its own, so its framework path is passed explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
CLT=/Library/Developer/CommandLineTools/Library/Developer
FW=$CLT/Frameworks
swift test --build-system native \
  -Xswiftc -F -Xswiftc $FW \
  -Xlinker -F -Xlinker $FW \
  -Xlinker -rpath -Xlinker $FW \
  -Xlinker -rpath -Xlinker $CLT/usr/lib "$@"
