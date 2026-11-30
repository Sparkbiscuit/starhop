#!/usr/bin/env bash
# The wordmark sheet (wordmarks.swift): Tools/promo/identity/build.sh [outdir]
# Needs the One hop render (ictool, below) and the storyboards' galaxy and badge (Tools/promo/storyboard/frames.py, previz.py).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
cd "$root"
mkdir -p build/identity
ictool="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
[[ -f build/identity/icon-1024.png ]] || "$ictool" App/Resources/AppIcon.icon --export-image --output-file build/identity/icon-1024.png \
  --platform iOS --rendition Default --width 1024 --height 1024 --scale 1 >/dev/null
swiftc -O -o build/identity/wordmarks "$here/wordmarks.swift"
build/identity/wordmarks "${1:-docs/design/wordmark/round1}"
