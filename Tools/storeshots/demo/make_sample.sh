#!/bin/bash
# The sample sky's bundle (docs/design/sample-sky.md, The sample): the whole demo library and its covers, as the
# app ships them in App/Resources/Sample.
#
#   Tools/storeshots/demo/make_sample.sh
#
# Copies `Starhop Demo.segue.json` (make_demo.py) to App/Resources/Sample/sample.segue.json, and writes each cover
# in covers/ (make_covers.swift) as a 512 px HEIC, App/Resources/Sample/covers/<slug>.heic, with macOS's sips at
# its default quality. Run it again whenever the demo library or its covers change. It prints the covers' total
# size; on 2026-12-01 that was about 0.7 MB for the 44 (the PNGs are 3.3 MB).
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
out="$root/App/Resources/Sample"
library="$here/Starhop Demo.segue.json"

if [[ ! -f "$library" ]]; then
    echo "No demo library at $library: run python3 Tools/storeshots/demo/make_demo.py first." >&2
    exit 1
fi
shopt -s nullglob
pngs=("$here"/covers/*.png)
if (( ${#pngs[@]} == 0 )); then
    echo "No covers in $here/covers: run Tools/storeshots/demo/make_covers.swift first." >&2
    exit 1
fi

mkdir -p "$out/covers"
rm -f "$out"/covers/*.heic
cp "$library" "$out/sample.segue.json"
for png in "${pngs[@]}"; do
    slug="$(basename "$png" .png)"
    sips -s format heic -Z 512 "$png" --out "$out/covers/$slug.heic" >/dev/null
done

count=$(ls "$out"/covers/*.heic | wc -l | tr -d ' ')
bytes=$(cat "$out"/covers/*.heic | wc -c | tr -d ' ')
echo "Wrote $out/sample.segue.json and $count covers, $bytes bytes in all."
