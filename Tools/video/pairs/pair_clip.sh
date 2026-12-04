#!/usr/bin/env bash
# One pair clip from a filming session (docs/marketing/plan.md): Nick mixing two named songs, cut vertical, graded
# lightly, with "Song A > Song B" on the picture and a small "Starhop DJ" label while the app is on screen, then a
# trim per platform with an upload copy under 10 MB. Nothing templated: the text is plain SF Pro straight on the
# picture (pair_text.swift), there's no logo card, and the grade stays close to how the room really looks (Nick,
# 2026-12-03: "It can look nice and polished, it just can't look like unsupervised, human out of the loop claudeslop").
#
#   PHONE=<phone clip> A="Song A" B="Song B" IN=<s> OUT=<s> Tools/video/pairs/pair_clip.sh <out dir> <name>
#
# PHONE is the phone's upright clip, with the speaker's sound. IN and OUT are times in it: open on the blend
# already playing. The rest is optional:
#   SCREEN=<Mac screen recording of djay, no sound> with OFFSET=<s> (the recording's time = the phone's + OFFSET,
#     from the clap: Tools/video/pairs/find_clap.sh gives the phone's) and LAYOUT=inset (the screen as a card near
#     the top, the default when SCREEN is set) or stack (the screen across the top, the phone below).
#   CAP="0.3-4.5": when the pair's name shows, in seconds from the clip's start (fades a quarter second each way);
#     CAP_Y (default 0.135) is its line's centre, under the apps' top bar. INSET_Y (default 370 px) is the card's top.
#   APP="t0-t1": when the app is on screen, for the "Starhop DJ" label (LABEL_Y, default 0.70, above the apps' caption area; LABEL_X 0.5).
#   GRADE=light (default) | none. DESHAKE=1 runs ffmpeg's deshake (no vidstab in this build).
#   PLATFORMS="tiktok:0-end reels:0-end shorts:0-58 x:0-end": each one's trim, from the clip's start.
#   CROP_Y=<0..1>: where the phone's frame is cut to 9:16 when it's taller or wider (default 0.5, the middle).
# Writes <out dir>/<name>-master.mp4 (1080x1920, 30 fps, near-lossless) and <name>-<platform>.mp4 for each
# platform, each under 10 MB.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
out=${1:?out dir}; name=${2:?name}
: "${PHONE:?PHONE}" "${A:?A}" "${B:?B}" "${IN:?IN}" "${OUT:?OUT}"
mkdir -p "$out"
bin="$root/build/video/bin"; mkdir -p "$bin"
[[ $bin/pair-text -nt $here/pair_text.swift ]] || swiftc -O -o "$bin/pair-text" "$here/pair_text.swift"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

dur=$(python3 -c "print(round($OUT - $IN, 3))")
cap=${CAP:-0.3-4.5}; c0=${cap%-*}; c1=${cap#*-}
TEXT="$A > $B" Y=${CAP_Y:-0.135} "$bin/pair-text" "$work/cap.png"
inputs=(-ss "$IN" -t "$dur" -i "$PHONE" -loop 1 -t "$dur" -i "$work/cap.png")
crop_y=${CROP_Y:-0.5}
# The phone's frame, cut to 9:16 and scaled to 1080x1920.
phone="[0:v]scale=w='if(gt(a,9/16),-2,1080)':h='if(gt(a,9/16),1920,-2)',crop=1080:1920:(iw-1080)/2:(ih-1920)*$crop_y"
[[ ${DESHAKE:-0} == 1 ]] && phone="$phone,deshake"
case ${GRADE:-light} in
  light) phone="$phone,eq=contrast=1.05:saturation=1.06:gamma=0.98,unsharp=5:5:0.35" ;;
  none) ;;
  *) echo "GRADE is light or none" >&2; exit 2 ;;
esac
graph="$phone,setsar=1,fps=30[ph]"
last="ph"; next=2
if [[ -n ${SCREEN:-} ]]; then
  s_in=$(python3 -c "print(round($IN + ${OFFSET:-0}, 3))")
  inputs+=(-ss "$s_in" -t "$dur" -i "$SCREEN")
  if [[ ${LAYOUT:-inset} == stack ]]; then
    graph="$graph;[$next:v]scale=1080:-2,setsar=1,fps=30[sc];[ph]crop=1080:1920-608:0:(1920-(1920-608))*$crop_y,pad=1080:1920:0:608[phs];[phs][sc]overlay=0:0[v$next]"
  else
    graph="$graph;[$next:v]scale=960:-2,setsar=1,fps=30,format=rgba,geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='if(lte(hypot(max(0,abs(X-W/2)-(W/2-28)),max(0,abs(Y-H/2)-(H/2-28))),28),255,0)'[sc];[$last][sc]overlay=60:${INSET_Y:-370}[v$next]"
  fi
  last="v$next"; next=$((next + 1))
fi
graph="$graph;[1:v]format=rgba,fade=in:st=$c0:d=0.25:alpha=1,fade=out:st=$(python3 -c "print(max(0,$c1-0.25))"):d=0.25:alpha=1[cap];[$last][cap]overlay=0:0:enable='between(t,$c0,$c1)'[vc]"
last="vc"
if [[ -n ${APP:-} ]]; then
  a0=${APP%-*}; a1=${APP#*-}
  TEXT="Starhop DJ" SIZE=38 WEIGHT=medium Y=${LABEL_Y:-0.70} X=${LABEL_X:-0.5} OPACITY=0.92 "$bin/pair-text" "$work/label.png"
  inputs+=(-loop 1 -t "$dur" -i "$work/label.png")
  graph="$graph;[$next:v]format=rgba,fade=in:st=$a0:d=0.2:alpha=1,fade=out:st=$(python3 -c "print(max(0,$a1-0.2))"):d=0.2:alpha=1[lab];[$last][lab]overlay=0:0:enable='between(t,$a0,$a1)'[vl]"
  last="vl"; next=$((next + 1))
fi
graph="$graph;[$last]format=yuv420p[vout]"

master="$out/$name-master.mp4"
ffmpeg -hide_banner -loglevel error -y "${inputs[@]}" -filter_complex "$graph" -map "[vout]" -map 0:a? \
  -c:v libx264 -preset slow -crf 14 -profile:v high -pix_fmt yuv420p -c:a aac -b:a 256k -ar 48000 \
  -movflags +faststart "$master"
echo "$master ($(du -h "$master" | cut -f1))"

# The platforms' trims, each under 10 MB: two-pass x264 at the rate that fits, AAC at 128k.
for spec in ${PLATFORMS:-tiktok:0-end reels:0-end shorts:0-58 x:0-end}; do
  p=${spec%%:*}; range=${spec#*:}; t0=${range%-*}; t1=${range#*-}
  [[ $t1 == end ]] && t1=$dur
  t1=$(python3 -c "print(min($t1, $dur))")
  d=$(python3 -c "print(round($t1 - $t0, 3))")
  kbps=$(python3 -c "print(max(600, int((9.4 * 8 * 1024) / $d - 128)))")
  dst="$out/$name-$p.mp4"
  ffmpeg -hide_banner -loglevel error -y -ss "$t0" -t "$d" -i "$master" -c:v libx264 -preset slow -b:v "${kbps}k" \
    -pass 1 -passlogfile "$work/pass" -an -f mp4 /dev/null
  ffmpeg -hide_banner -loglevel error -y -ss "$t0" -t "$d" -i "$master" -c:v libx264 -preset slow -b:v "${kbps}k" \
    -maxrate "$((kbps * 3 / 2))k" -bufsize "$((kbps * 2))k" -pass 2 -passlogfile "$work/pass" -pix_fmt yuv420p \
    -c:a aac -b:a 128k -movflags +faststart "$dst"
  size=$(stat -f %z "$dst")
  (( size < 10 * 1000 * 1000 )) || echo "warning: $dst is $size bytes, over 10 MB" >&2
  echo "$dst ($(python3 -c "print(round($size / 1e6, 2))") MB, ${d}s)"
done
