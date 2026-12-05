#!/usr/bin/env bash
# One command for the App Store pictures: raw frames, then composition.
#
#   Tools/storeshots/run.sh [--no-capture] [--no-build] [--device phone|ipad|mac|duo|banner]... [--only NAME[,NAME...]]
#
#   1. capture.sh   builds the app, boots each simulator (one at a time, under the shots lock), shoots every line
#                   of shots.txt on the demo library, and takes the Mac's window; raw frames go to
#                   build/storeshots/raw/<device>/ (and raw/banner/ for the sky banners).
#   2. compose      compiles compose.swift (only when it changed) and draws every final file into
#                   build/storeshots/out/: <device>/<nn>-<slug>.png with captions, the night sky, the hop line
#                   and the Pro tag, a contact sheet per device, header/, search-results/, og/ and site/.
#
# It is idempotent: the frames are shot again and overwritten, and composition is seeded, so the same frames
# give the same files. --no-capture composes from the frames already in build/storeshots/raw (the quick loop
# when tuning config.json, the caption words or the hop line); --device and --only narrow the capture.
# README.md has the layout, the flags the app takes and what to do when a device can't be shot.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
capture=1
capture_args=()
while [[ $# -gt 0 ]]; do
  case $1 in
    --no-capture) capture=0; shift ;;
    --no-build) capture_args+=(--no-build); shift ;;
    --device|--only) capture_args+=("$1" "$2"); shift 2 ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done

status=0
cd "$root" || exit 1

if (( capture )); then
  "$here/capture.sh" ${capture_args[@]+"${capture_args[@]}"} || status=1
fi

# Compile the composer when it's missing or older than its source (swiftc under the time limit, never bare:
# docs/lessons.md, 2026-11-18).
bin="$root/build/storeshots/bin/compose"
mkdir -p "$root/build/storeshots/bin"
/Users/nichris/Desktop/Starhop/Tools/time-limit.sh 600 "$here/compile.sh" "$bin" || { echo "compose.swift didn't compile" >&2; exit 1; }
"$bin" --config "$here/config.json" --raw "$root/build/storeshots/raw" --out "$root/build/storeshots/out" || status=1
# The Search Results art (1.1.1): Slowmo Summer's key and BPM over Try Next's first three rows, cut from the 6.9"
# shot at the rows measured on it (search-art.swift), into the 2168x1030 safe area of a 3840x2560 canvas.
trynext="$root/build/storeshots/raw/phonemax/song-trynext.png"
if [[ -f $trynext ]]; then
  art="$root/build/storeshots/bin/search-art"
  [[ $art -nt $here/search-art.swift ]] || /Users/nichris/Desktop/Starhop/Tools/time-limit.sh 600 swiftc -O -o "$art" "$here/search-art.swift" || status=1
  mkdir -p "$root/build/storeshots/out/search-results"
  (cd "$root" && "$art" "$trynext" "$root/build/storeshots/out/search-results/search-results-3840x2560.png" 360 625 1560 2545) || status=1
fi

echo >&2
echo "outputs: $root/build/storeshots/out" >&2
echo "contact sheets: $root/build/storeshots/out/{iphone,ipad,mac,duo}/contact.png (and contact-search.png: the first three at 230px)" >&2
exit $status
