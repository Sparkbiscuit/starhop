#!/usr/bin/env bash
# Builds the storyboards (board.swift) into docs/marketing/store/storyboard/: the blank templates for Nick, and the
# AD's version filled in from the demo store's raw shots.
#   Tools/promo/storyboard/build.sh [outdir]
# The App Preview also uses the raw frames in shots.txt here (Jot with the keyboard down); shoot them first if missing.
# FRAMES=<dir> also writes every v3 frame alone at its real size, for checking captions against the picture.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
mkdir -p "$root/build/promo"
swiftc -O -swift-version 5 -o "$root/build/promo/storyboard" "$here/board.swift"
cd "$root"
# The logo on the end cards (docs/design/wordmark.md: plain A, and A5's sign-off): One hop's render and the name's outlines.
[[ -f build/identity/r2/words.json && -f build/identity/icon-1024.png ]] || Tools/promo/identity/build.sh assets
# The App Preview v3 ground (Tools/promo/preview-sky.swift).
[[ -f build/promo/previz/v3/ap-sky.png ]] || Tools/promo/run.sh ap-sky build/promo/previz/v3 >/dev/null
# The raw store frames live in the main checkout's build/ (a worktree has none of its own).
if [[ -z ${PROMO_RAW:-} ]]; then
  PROMO_RAW="$root/build/storeshots/raw"
  [[ -d $PROMO_RAW ]] || PROMO_RAW="$(cd "$(git -C "$root" rev-parse --git-common-dir)/.." && pwd)/build/storeshots/raw"
  export PROMO_RAW
fi
"$root/build/promo/storyboard" "${1:-docs/marketing/store/storyboard}"
