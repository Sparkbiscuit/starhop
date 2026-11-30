#!/bin/sh
# The site's icons, all from One hop (App/Resources/AppIcon.icon; docs/design/icon.md):
#   icon-56/84/128/192/288.png  Xcode's own Icon Composer renderer (ictool), iOS Default, at each size: the masked
#                               icon with its Liquid Glass hop, transparent corners.
#   apple-touch-icon.png        180 px, full square and opaque (iOS rounds it): the four layers flat over the fill.
#   favicon.png                 48 px, site/favicon.svg rasterized by Chrome, so the fallback and the tab match.
#   favicon.svg                 hand-drawn simplification for 16 and 32 px; edit it directly.
#   og.png                      the share card: plain A on the og sky, drawn by Tools/storeshots/compose.swift.
#
#   Tools/site/make-icons.sh            (needs Xcode, ffmpeg, Chrome; the og card needs build/storeshots/raw/banner/og.png)
set -eu
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ICON="$ROOT/App/Resources/AppIcon.icon"
BUILD="$ROOT/build/site-icons"
ICTOOL="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
mkdir -p "$BUILD"

for n in 56 84 128 192 288; do
  "$ICTOOL" "$ICON" --export-image --output-file "$BUILD/icon-$n.png" --platform iOS --rendition Default \
    --width $n --height $n --scale 1 >/dev/null
  # ictool writes 16 bits a channel; 8 is all a browser shows, at about half the bytes.
  ffmpeg -loglevel error -y -i "$BUILD/icon-$n.png" -vf format=rgba -pred mixed "$ROOT/site/icon-$n.png"
done

# The fill is icon.json's solid (7, 10, 20); the light layer is plus-lighter, so it's added, premultiplied.
A="$ICON/Assets"
ffmpeg -loglevel error -y -f lavfi -i "color=c=0x070a14:s=1024x1024" -i "$A/plate.png" -i "$A/sand.png" -i "$A/hop.png" -i "$A/light.png" \
  -filter_complex "[0][1]overlay[p];[p][2]overlay[s];[s][3]overlay,format=rgb24[h];[4]format=rgba,premultiply=inplace=1,format=rgb24[l];[h][l]blend=all_mode=addition,scale=180:180:flags=lanczos" \
  -frames:v 1 -pred mixed "$ROOT/site/apple-touch-icon.png"

cat > "$BUILD/favicon.html" <<HTML
<!doctype html><meta charset="utf-8"><style>html,body{margin:0;background:transparent}img{display:block;width:48px;height:48px}</style>
<img src="$ROOT/site/favicon.svg">
HTML
"$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --window-size=48,48 \
  --default-background-color=00000000 --user-data-dir="$BUILD/chrome" --screenshot="$ROOT/site/favicon.png" \
  "file://$BUILD/favicon.html" >/dev/null 2>&1
rm -rf "$BUILD/chrome"

# The share card: compose.swift's openGraphCard draws plain A (site/icon-288.png and the face's drawn name, from
# Tools/promo/identity) on the og sky.
if [ -f "$ROOT/build/storeshots/raw/banner/og.png" ]; then
  [ -f "$ROOT/build/identity/r2/words.json" ] || "$ROOT/Tools/promo/identity/build.sh" assets
  [ -x "$BUILD/compose" ] && [ "$BUILD/compose" -nt "$ROOT/Tools/storeshots/compose.swift" ] || \
    swiftc -O "$ROOT/Tools/storeshots/compose.swift" -o "$BUILD/compose"
  (cd "$ROOT" && "$BUILD/compose" --config Tools/storeshots/config.json --raw build/storeshots/raw --out "$BUILD/assets" --mode assets >/dev/null || true)
  cp "$BUILD/assets/og/og.png" "$ROOT/site/og.png"
else
  echo "skip og.png: no build/storeshots/raw/banner/og.png"
fi
for f in icon-56 icon-84 icon-128 icon-192 icon-288 apple-touch-icon favicon og; do
  echo "site/$f.png $(sips -g pixelWidth -g pixelHeight "$ROOT/site/$f.png" | awk '/pixel/{printf "%s ", $2}')"
done
