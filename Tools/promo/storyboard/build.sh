#!/usr/bin/env bash
# Builds the blank storyboard templates (board.swift) into docs/marketing/store/storyboard/.
#   Tools/promo/storyboard/build.sh [outdir]
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
mkdir -p "$root/build/promo"
swiftc -O -swift-version 5 -o "$root/build/promo/storyboard" "$here/board.swift"
cd "$root"
"$root/build/promo/storyboard" "${1:-docs/marketing/store/storyboard}"
