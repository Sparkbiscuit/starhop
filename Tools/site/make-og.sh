#!/bin/sh
# Writes site/og.png, the 1200x630 share card: the stand-in sky, with the app icon and "Starhop" over a night band
# at 82% (docs/marketing/store/visual-system.md, Open Graph). A PLACEHOLDER until the store pipeline renders the real one
# from the real sky banner; the same name, so nothing else changes.
#
#   python3 -I Tools/site/make-art.py && Tools/site/make-og.sh
set -eu
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
BUILD="$ROOT/build/site"
CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
[ -f "$BUILD/og-sky.png" ] || { echo "run Tools/site/make-art.py first"; exit 1; }
cat > "$BUILD/og.html" <<EOF
<!doctype html>
<meta charset="utf-8">
<style>
  html, body { margin: 0; width: 1200px; height: 630px; overflow: hidden; background: #060911; }
  .card { position: relative; width: 1200px; height: 630px; background: url("og-sky.png") center / 1200px 630px no-repeat; font-family: -apple-system, "SF Pro Display", "Helvetica Neue", Arial, sans-serif; }
  .band { position: absolute; left: 0; top: 0; bottom: 0; width: 420px; background: rgb(6 9 17 / 0.82); display: flex; flex-direction: column; justify-content: center; padding-left: 64px; }
  img { width: 120px; height: 120px; display: block; }
  .name { margin-top: 28px; font-size: 64px; font-weight: 700; letter-spacing: -0.02em; line-height: 1; color: #E8ECF4; }
</style>
<div class="card"><div class="band"><img src="$ROOT/site/icon-288.png" alt=""><div class="name">Starhop</div></div></div>
EOF
"$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --window-size=1200,630 \
  --user-data-dir="$BUILD/chrome-og" --screenshot="$ROOT/site/og.png" "file://$BUILD/og.html" >/dev/null 2>&1
rm -rf "$BUILD/chrome-og"
file "$ROOT/site/og.png"
