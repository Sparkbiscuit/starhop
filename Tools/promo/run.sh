#!/usr/bin/env bash
# Builds the promo kit against the app's own nebula renderer and key palette (read, never edited) and renders.
#   Tools/promo/run.sh <piece|family|all> [outdir]     e.g. run.sh iap, run.sh store-01, run.sh all build/promo
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
bin="$root/build/promo/kit"
mkdir -p "$root/build/promo"
srcs=("$here"/*.swift "$root/App/Features/Network/StarMapNebula.swift" "$root/Packages/StarhopCore/Sources/StarhopCore/Design/KeyPaletteTable.swift")
newest=$(ls -t "${srcs[@]}" | head -1)
if [[ ! -x $bin || $newest -nt $bin ]]; then
  swiftc -O -swift-version 5 -module-name Promo -o "$bin" "${srcs[@]}"
fi
cd "$root"
"$bin" "${1:-all}" "${2:-build/promo}"
