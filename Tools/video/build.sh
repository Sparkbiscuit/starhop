#!/usr/bin/env bash
# Builds Starhop's social cut (9:16, 24.9 s) from the storyboards' galaxy, the app's own Jot sheet and music v3:
#   Tools/video/build.sh                 # build/video/social/starhop-social.mp4
#   PARTS=8 Tools/video/build.sh         # render in 8 processes (default 6)
# Frames go to build/video/social/frames/ (about 2 MB each at full size); nothing in build/ is committed.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cd "$root"
# The music's stems and the Jot capture live in the main checkout's build/ (a worktree has none of its own).
main=$(cd "$(git rev-parse --git-common-dir)/.." && pwd)
music=${MUSIC:-$main/build/music/v3}
[[ -f $music/master/stems/starhop-v3-808-sync/kick.wav && -f $music/stems/starhop-v3-social-25/kick.wav ]] \
  || { echo "no music v3 stems under $music (the sync take's and the social edit's)"; exit 1; }
jot=${JOT:-$main/build/storeshots/raw/phone/07-jot-down.png}
[[ -f $jot ]] || { echo "no Jot capture at $jot (Tools/storeshots with -StarhopDemoStore YES)"; exit 1; }
# The logo's outlines and One hop's render (docs/design/wordmark.md).
[[ -f build/identity/r2/words.json && -f build/identity/icon-1024.png ]] || Tools/promo/identity/build.sh assets
frames=build/video/social/frames
rm -rf "${frames:?}"
mkdir -p "$frames"
python3 -I Tools/video/scene.py build/video/scene.json
# The sprites and the music need numpy and Pillow, which the system Python has.
/usr/bin/python3 Tools/video/sprites.py "$jot" build/video/sprites
/usr/bin/python3 Tools/video/music.py "$music" build/video/social/mix.wav 24.9
# Apple's badge, as it is, at twice the size it's drawn.
rsvg-convert -h 172 docs/marketing/store/badges/app-store-black.svg -o build/video/badge-black.png
swiftc -O -swift-version 5 -o build/video/film Tools/video/film/kit.swift Tools/video/film/ui.swift Tools/video/film/main.swift
parts=${PARTS:-6}
for ((k = 0; k < parts; k++)); do
  build/video/film --out "$frames" --every "$parts" --part "$k" &
done
wait
# H.264 High, BT.709, for the apps; AAC 256 kbps, 1 dB under the mix so AAC's overshoot stays under -1 dBTP and the
# cut sits at the platforms' -14 LUFS.
ffmpeg -v error -y -framerate 30 -i "$frames/%04d.png" -i build/video/social/mix.wav -af volume=-1dB \
  -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -c:v libx264 -preset slow -crf 16 -profile:v high \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
  -c:a aac -b:a 256k -ar 48000 -t 24.9 -movflags +faststart build/video/social/starhop-social.mp4
ls -la build/video/social/starhop-social.mp4
