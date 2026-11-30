#!/usr/bin/env bash
# Builds Starhop's social cut (9:16, 23.8 s) from the storyboards' galaxy and music v3's social edit:
#   Tools/video/build.sh                 # build/video/social/starhop-social.mp4
#   PARTS=8 Tools/video/build.sh         # render in 8 processes (default 6)
# Frames go to build/video/social/frames/ (about 0.5 s each at full size); nothing in build/ is committed.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cd "$root"
# The music's stems live in the main checkout's build/ (a worktree has none of its own).
main=$(cd "$(git rev-parse --git-common-dir)/.." && pwd)
stems=${STEMS:-$main/build/music/v3/stems/starhop-v3-social-25}
[[ -f $stems/kick.wav ]] || { echo "no stems at $stems (music v3's social cut)"; exit 1; }
# The logo's outlines and One hop's render (docs/design/wordmark.md).
[[ -f build/identity/r2/words.json && -f build/identity/icon-1024.png ]] || Tools/promo/identity/build.sh assets
mkdir -p build/video/social/frames
python3 -I Tools/video/scene.py build/video/scene.json
# Apple's badge, as it is, at twice the size it's drawn.
rsvg-convert -h 172 docs/marketing/store/badges/app-store-black.svg -o build/video/badge-black.png
swiftc -O -swift-version 5 -o build/video/film Tools/video/film/kit.swift Tools/video/film/ui.swift Tools/video/film/main.swift
parts=${PARTS:-6}
for ((k = 0; k < parts; k++)); do
  build/video/film --out build/video/social/frames --every "$parts" --part "$k" &
done
wait
# The mix: the stems summed back (they sum to the master exactly), 48 kHz.
ins=()
for s in kick drums bass keys vocals vocal-chops fx reverb-delay; do ins+=(-i "$stems/$s.wav"); done
ffmpeg -v error -y "${ins[@]}" -filter_complex "amix=inputs=8:normalize=0:duration=longest" -c:a pcm_s24le build/video/social/mix.wav
# H.264 High, BT.709, for the apps; AAC 256 kbps.
ffmpeg -v error -y -framerate 30 -i build/video/social/frames/%04d.png -i build/video/social/mix.wav \
  -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -c:v libx264 -preset slow -crf 16 -profile:v high \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
  -c:a aac -b:a 256k -ar 48000 -t 23.8 -movflags +faststart build/video/social/starhop-social.mp4
ls -la build/video/social/starhop-social.mp4
