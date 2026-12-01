#!/usr/bin/env bash
# Builds Starhop's social cut (9:16, 24.9 s): a galaxy rendered in Blender, one forward flight through it, the app's
# own pieces composited over it, and music v3.
#   Tools/video/build.sh                 # the final: Cycles at 1080x1920 (about 10 hours on the M2 Max)
#   PREVIEW=1 Tools/video/build.sh       # a preview: Cycles at 540x960, 20 samples (about 2 hours)
#   SKY_ONLY=1 / COMP_ONLY=1             # just the Blender sky, or just the composite and encode over a sky already there
#   SKY=build/video/sky-mix               # the sky's frames from another folder
# The sky resumes where it stopped (frames already rendered are kept), so an interrupted night picks up again.
# Frames go to build/video/sky*/ and build/video/social/frames/; nothing in build/ is committed.
#   Tools/video/flight.py      the galaxy and the camera path (build/video/flight.json, flight-scene.json)
#   Tools/video/blender/sky.py the sky, in Nick's Steam Blender, headless
#   Tools/video/film/          the app's pieces over the sky, on the flight's own cameras
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cd "$root"
blender=${BLENDER:-"$HOME/Library/Application Support/Steam/steamapps/common/Blender/Blender.app/Contents/MacOS/Blender"}
# The music's stems and the Jot capture live in the main checkout's build/ (a worktree has none of its own).
main=$(cd "$(git rev-parse --git-common-dir)/.." && pwd)
music=${MUSIC:-$main/build/music/v3}
[[ -f $music/master/stems/starhop-v3-808-sync/kick.wav && -f $music/stems/starhop-v3-social-25/kick.wav ]] \
  || { echo "no music v3 stems under $music (the sync take's and the social edit's)"; exit 1; }
jot=${JOT:-$main/build/storeshots/raw/phone/07-jot-down.png}
[[ -f $jot ]] || { echo "no Jot capture at $jot (Tools/storeshots with -StarhopDemoStore YES)"; exit 1; }
[[ -x $blender ]] || { echo "no Blender at $blender"; exit 1; }
# The logo's outlines and One hop's render (docs/design/wordmark.md).
[[ -f build/identity/r2/words.json && -f build/identity/icon-1024.png ]] || Tools/promo/identity/build.sh assets

if [[ -n ${PREVIEW:-} ]]; then
  sky=${SKY:-build/video/sky-prev}; res=540x960; samples=${SAMPLES:-20}; out=build/video/social/starhop-social-preview.mp4
else
  sky=${SKY:-build/video/sky}; res=1080x1920; samples=${SAMPLES:-32}; out=build/video/social/starhop-social.mp4
fi
mkdir -p build/video/social
# The flight and its galaxy need numpy, which the system Python has.
/usr/bin/python3 Tools/video/flight.py

if [[ -z ${COMP_ONLY:-} ]]; then
  # A Metal GPU reset (another app's fault) kills Cycles mid-frame ("innocent victim"): Blender is restarted and picks
  # up at the first missing frame, up to 30 times.
  mkdir -p "$sky"
  for ((try = 1; try <= 30; try++)); do
    "$blender" -b --factory-startup -P Tools/video/blender/sky.py -- --flight build/video/flight.json --out "$sky" \
      --engine cycles --res "$res" --samples "$samples" --skip-existing 2>&1 | grep -E "^(SCENE|FRAME|DONE|Error|Traceback)" || true
    n=$(ls "$sky" | grep -c '\.png$' || true)
    [[ $n -ge 747 ]] && break
    echo "the sky has $n of 747 frames after try $try: restarting Blender"
  done
  [[ $n -ge 747 ]] || { echo "the sky has $n of 747 frames: run again to resume"; exit 1; }
fi
[[ -n ${SKY_ONLY:-} ]] && exit 0

frames=build/video/social/frames
rm -rf "${frames:?}"
mkdir -p "$frames"
# The sprites and the music need numpy and Pillow, which the system Python has.
/usr/bin/python3 Tools/video/sprites.py "$jot" build/video/sprites
/usr/bin/python3 Tools/video/music.py "$music" build/video/social/mix.wav 24.9
# Apple's badge, as it is, at twice the size it's drawn.
rsvg-convert -h 172 docs/marketing/store/badges/app-store-black.svg -o build/video/badge-black.png
# The wordmark is drawn by the identity sheets' own comet.swift.
swiftc -O -swift-version 5 -o build/video/film Tools/video/film/kit.swift Tools/video/film/ui.swift Tools/video/film/main.swift Tools/promo/identity/comet.swift
parts=${PARTS:-6}
for ((k = 0; k < parts; k++)); do
  build/video/film --sky "$sky" --out "$frames" --every "$parts" --part "$k" \
    --scene build/video/flight-scene.json --flight build/video/flight.json &
done
wait
# H.264 High, BT.709, for the apps; AAC 256 kbps, 1 dB under the mix so AAC's overshoot stays under -1 dBTP and the
# cut sits at the platforms' -14 LUFS.
ffmpeg -v error -y -framerate 30 -i "$frames/%04d.png" -i build/video/social/mix.wav -af volume=-1dB \
  -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -c:v libx264 -preset slow -crf 16 -profile:v high \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
  -c:a aac -b:a 256k -ar 48000 -t 24.9 -movflags +faststart "$out"
ls -la "$out"
