#!/usr/bin/env bash
# The three custom product pages' frames (docs/marketing/app-store/screenshots.md, Custom product pages), end to end:
# the source screenshots Read Screenshots reads (page_sources.py), the raw frames from CHECKOUT's Debug build on the
# demo store (pages.txt through Tools/promo/review/gate-shots.sh, which takes the shared shots lock), then the sets
# (compose.swift with pages.json). Run it from the checkout whose Tools you want; CHECKOUT is the build to shoot.
#
#   CHECKOUT=<worktree with a built Debug app> Tools/storeshots/pages.sh [--no-capture] [--only NAME[,NAME...]]
#
# Out: build/storeshots/out-pages/<page>-<device>/ (requests, notes and beginners; iphone, iphone-69, ipad), each
# with its frames and contact sheets. Nothing here goes to App Store Connect: the art director passes the frames,
# Nick sees them, then the lead uploads.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cd "$root"
capture=1; only=()
while (( $# )); do
  case $1 in
    --no-capture) capture=0; shift ;;
    --only) only=(--only "$2"); shift 2 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
pages=build/storeshots/pages
mkdir -p "$pages/shots" "$pages/raw/phone" "$pages/raw/phonemax" "$pages/raw/ipad" build/storeshots/sources

if (( capture )); then
  : "${CHECKOUT:?set CHECKOUT to the worktree whose Debug build to shoot}"
  /usr/bin/python3 "$here/page_sources.py" build/storeshots/sources
  Tools/promo/review/gate-shots.sh ${only[@]+"${only[@]}"} "$here/pages.txt" "$pages/shots"
fi
# gate-shots names a frame <device>-<name>.png; the composer finds it at raw/<raw device>/<name>.png.
for f in "$pages"/shots/*.png; do
  [[ -e $f ]] || continue
  base=$(basename "$f" .png); device=${base%%-*}; name=${base#*-}
  case $device in phone) raw=phone ;; max) raw=phonemax ;; ipad) raw=ipad ;; *) continue ;; esac
  cp -c "$f" "$pages/raw/$raw/$name.png" 2>/dev/null || cp "$f" "$pages/raw/$raw/$name.png"
done

bin=build/storeshots/bin/compose
/Users/nichris/Desktop/Starhop/Tools/time-limit.sh 600 "$here/compile.sh" "$bin"
"$bin" --config "$here/pages.json" --raw "$pages/raw" --out build/storeshots/out-pages --mode sets
