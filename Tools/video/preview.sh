#!/usr/bin/env bash
# Builds the App Preview (docs/marketing/store/storyboard/app-preview-v3.pdf) from the take director's takes and
# music v3: bars 7 to 20, then the ring-out, 29.5 s.
#   Tools/video/preview.sh [phone]
# The takes: Tools/video/take.sh on the release build records them to its build/video/raw/<device>/; copy them (each
# .mov with its .yavg.txt) to this checkout's build/video/raw/<device>/, with the stills of the static bars (a plain
# launch on the same build, demo library: onesong-glasshouse.png). RAW=<dir> reads them from elsewhere.
# Full screen (App Review 2.3.4): every shot is the whole capture, with captions only where the screen has room
# (preview_cuts.py, FULL). FRAMED=1 cuts the floated version, which App Review rejects.
# Out: build/video/preview/starhop-preview-<device>.mp4 (H.264 High 4.0 at 12 Mbps at most, 30 fps, AAC 256 kbps stereo,
# as App Store Connect takes previews).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cd "$root"
device=${1:-phone}
raw=${RAW:-build/video/raw/$device}
main=$(cd "$(git rev-parse --git-common-dir)/.." && pwd)
music=${MUSIC:-$main/build/music/v3}
export PROMO_RAW=${PROMO_RAW:-$main/build/storeshots/raw}
out=build/video/preview
mkdir -p "$out"
[[ -f build/identity/r2/words.json && -f build/identity/icon-1024.png ]] || Tools/promo/identity/build.sh assets
[[ -f build/promo/previz/v3/ap-sky.png && -f build/promo/previz/v3/ap-sky-ipad.png ]] || Tools/promo/run.sh ap-sky build/promo/previz/v3 >/dev/null
# The music: the take from 0.05 beat before bar 7, the 25-second edit's button from bar 21, faded over the last 0.9 s.
/usr/bin/python3 Tools/video/music.py "$music" "$out/mix.wav" 29.5 23.95 0.9
/usr/bin/python3 Tools/video/preview_cuts.py "$device" "$raw" "$out/cuts-$device.json"
swiftc -O -swift-version 5 -o build/video/preview-film Tools/video/film/kit.swift Tools/video/film/ui.swift \
  Tools/promo/identity/comet.swift Tools/video/preview/main.swift
size=$(/usr/bin/python3 -c "import json,sys; s=json.load(open(sys.argv[1]))['size']; print(f'{s[0]}x{s[1]}')" "$out/cuts-$device.json")
file="$out/starhop-preview-$device.mp4"
# BT.709, limited range; 1 dB under the mix so AAC's overshoot stays under -1 dBTP.
build/video/preview-film "$out/cuts-$device.json" | ffmpeg -v error -y -f rawvideo -pix_fmt bgra -s "$size" -r 30 -i - \
  -i "$out/mix.wav" -af volume=-1dB \
  -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -c:v libx264 -preset slow -crf 14 -profile:v high -level:v 4.0 -maxrate 12M -bufsize 24M \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
  -c:a aac -b:a 256k -ar 48000 -ac 2 -t 29.5 -movflags +faststart "$file"
ls -la "$file"
