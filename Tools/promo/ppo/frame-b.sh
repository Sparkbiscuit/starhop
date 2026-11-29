#!/usr/bin/env bash
# Frame B of the first-frame test (Product Page Optimization, docs/marketing/strategy-2026-11-29.md): the Song page,
# captioned "Know what to play next", in place of frame 1 (the sky, "Your transitions, mapped"). Everything after the
# first frame stays as it is, so B is drawn by the store's own compositor (Tools/storeshots/compose.swift) with
# frame 1's night, line heights and caption face: only the screen and the words differ.
#
#   Tools/promo/ppo/frame-b.sh [--no-capture]
#
# The screen: Golden Mile's Song page scrolled to its sections, so Mixes Into (two saved mixes with their flames),
# Comes From and Try Next's first answer ("Should work", with its reasons) are all above the tab bar. Shot on the
# demo store on both iPhone sizes; writes docs/marketing/store/ppo/frame-b-iphone.png (1206 x 2622) and
# frame-b-iphone-69.png (1320 x 2868).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
cd "$root"
tmp="$root/build/promo/ppo"
mkdir -p "$tmp"
if [[ ${1:-} != --no-capture ]]; then
  printf '%s\n' 'phone|b-frame|9|-StarhopSong "Golden Mile" -StarhopSongScroll sections' > "$tmp/shots.txt"
  SHOTS_FILE="$tmp/shots.txt" Tools/storeshots/capture.sh --device phone --device phonemax
fi
python3 -I - "$tmp/config.json" <<'PY'
import json, sys
c = json.load(open("Tools/storeshots/config.json"))
out = {k: v for k, v in c.items() if k != "devices"}
out["devices"] = {}
for k in ("iphone", "iphone-69"):
    d = c["devices"][k]
    d["shots"] = [dict(d["shots"][0], name="b-frame", caption="Know what\nto play next")]
    d["line"] = d["line"][:2]          # frame 1's: B leaves at the height frame 2 enters
    out["devices"][k] = d
json.dump(out, open(sys.argv[1], "w"), indent=1)
PY
swiftc -O Tools/storeshots/compose.swift -o "$tmp/compose"
"$tmp/compose" --config "$tmp/config.json" --raw build/storeshots/raw --out "$tmp/out" --mode sets
mkdir -p docs/marketing/store/ppo
cp "$tmp/out/iphone/b-frame.png" docs/marketing/store/ppo/frame-b-iphone.png
cp "$tmp/out/iphone-69/b-frame.png" docs/marketing/store/ppo/frame-b-iphone-69.png
echo docs/marketing/store/ppo/frame-b-iphone.png docs/marketing/store/ppo/frame-b-iphone-69.png
