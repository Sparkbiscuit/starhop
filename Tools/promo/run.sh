#!/usr/bin/env bash
# Builds the promo kit against the app's own nebula renderer and key palette (read, never edited) and renders.
#   Tools/promo/run.sh <piece|family|all> [outdir]     e.g. run.sh iap, run.sh store-01, run.sh all build/promo
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
bin="$root/build/promo/kit"
mkdir -p "$root/build/promo"
srcs=("$here"/*.swift "$root/Tools/promo/identity/comet.swift" "$root/App/Features/Network/StarMapNebula.swift" "$root/Packages/StarhopCore/Sources/StarhopCore/Design/KeyPaletteTable.swift")
newest=$(ls -t "${srcs[@]}" | head -1)
if [[ ! -x $bin || $newest -nt $bin ]]; then
  swiftc -O -swift-version 5 -module-name Promo -o "$bin" "${srcs[@]}"
fi
cd "$root"
# The raw store frames live in the main checkout's build/ (a worktree has none of its own).
if [[ -z ${PROMO_RAW:-} ]]; then
  PROMO_RAW="$root/build/storeshots/raw"
  [[ -d $PROMO_RAW ]] || PROMO_RAW="$(cd "$(git -C "$root" rev-parse --git-common-dir)/.." && pwd)/build/storeshots/raw"
  export PROMO_RAW
fi
# The gate shots (shots/ in the main checkout) for the in-app mocks.
if [[ -z ${PROMO_SHOTS:-} ]]; then
  PROMO_SHOTS="$(cd "$(dirname "$PROMO_RAW")/../.." && pwd)/shots"
  export PROMO_SHOTS
fi
"$bin" "${1:-all}" "${2:-build/promo}"
