#!/usr/bin/env bash
# Records one App Preview take (docs/marketing/store/video.md, "The take director") on one simulator, on the
# demo library, then checks the recording: the sync flash's frames, where beat 0 falls, and the longest
# stretch with no frames.
#
#   Tools/video/take.sh [--no-build] <device> <take> -- <the take's launch arguments from video.md's table>
#
# device is phone (starhop-shots-max, the 6.9" preview), ipad (starhop-ipad13) or duo (starhop-duo). Each takes
# the orientation and posture it was left in, so turn it first. The take lands in build/video/raw/<device>/<take>.mov
# (gitignored). AFTER=seconds sets how long it records after the launch (default 30).
#
# The demo store's flags are added (-StarhopDemoStore YES -StarhopNoTips YES -StarhopPro pro -StarhopAppearance
# dark). Like Tools/storeshots/capture.sh, it builds Debug, takes the shots lock, boots and holds the simulator,
# copies the demo library into the app's container, and makes one throwaway launch first: the first launch after
# a boot is slow, and Booth opened too early shows its empty state. The Mac isn't covered; record its window
# with -StarhopScratch YES -StarhopWindowSize 1440x900.
#
# simctl io recordVideo writes a frame only when the screen changes, so a still count-in leaves a gap. The flash
# holds 50 ms so the recorder keeps it (2026-12-01).
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$here/../storeshots/lib.sh"
trap 'ss_release' EXIT
trap 'exit 130' INT TERM

build=1
[[ ${1:-} == --no-build ]] && { build=0; shift; }
device=${1:-}; take=${2:-}
[[ -n $device && -n $take && ${3:-} == -- ]] || { sed -n '2,19p' "$0"; exit 2; }
shift 3
case $device in
  phone) simname=starhop-shots-max ;;
  ipad) simname=starhop-ipad13 ;;
  duo) simname=starhop-duo ;;
  *) log "device is phone, ipad or duo"; exit 2 ;;
esac
udid=$(ss_udid "$simname")
[[ -n $udid ]] || { log "no simulator named $simname"; exit 1; }
out_dir="$ss_root/build/video/raw/$device"
out="$out_dir/$take.mov"
mkdir -p "$out_dir"

ss_make_demo
if (( build )); then
  (cd "$ss_root" && xcodegen generate --spec project.yml --quiet) || { log "xcodegen failed"; exit 1; }
  log "building for the iOS Simulator"
  tmo 1500 xcodebuild build -project "$ss_root/Starhop.xcodeproj" -scheme Starhop -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$ss_derived" \
    COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO > "$ss_root/build/video-take-build.log" 2>&1 \
    || { log "build failed: $ss_root/build/video-take-build.log"; exit 1; }
fi

ss_lock_acquire || exit 1
ss_boot "$udid" || { log "couldn't boot $simname"; exit 1; }
container=$(tmo 60 xcrun simctl get_app_container "$udid" "$ss_bundle" data)
ss_install_demo "$container"
common=(-StarhopDemoStore YES -StarhopNoTips YES -StarhopPro pro -StarhopAppearance dark)
tmo 60 xcrun simctl launch "$udid" "$ss_bundle" "${common[@]}" >/dev/null 2>&1 || true
sleep 8
tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
sleep 2

log "recording $take on $simname"
xcrun simctl io "$udid" recordVideo --codec=h264 --force "$out" > "$out_dir/$take.rec.log" 2>&1 &
recorder=$!
sleep 2
tmo 60 xcrun simctl launch "$udid" "$ss_bundle" "${common[@]}" "$@" >/dev/null
sleep "${AFTER:-30}"
kill -INT "$recorder"
wait "$recorder" 2>/dev/null
tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
ss_release

# The check: near-white frames are the flash; beat 0 is two beats after its first frame.
bpm=""
args=("$@")
for (( i = 0; i < ${#args[@]}; i++ )); do
  [[ ${args[$i]} == -StarhopTakeBPM ]] && bpm=${args[$((i + 1))]:-}
done
stats="$out_dir/$take.yavg.txt"
ffmpeg -v quiet -y -i "$out" -vf "scale=160:-1,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=$stats" \
  -f null - 2>/dev/null
python3 -I - "$stats" "${bpm:-0}" "$out" <<'EOF'
import re, sys
path, bpm, movie = sys.argv[1], float(sys.argv[2]), sys.argv[3]
rows, t = [], None
for line in open(path):
    m = re.search(r'pts_time:([\d.]+)', line)
    if m:
        t = float(m.group(1)); continue
    m = re.search(r'YAVG=([\d.]+)', line)
    if m and t is not None:
        rows.append((t, float(m.group(1))))
if not rows:
    sys.exit(f"no frames in {movie}")
white = [t for t, y in rows if y > 200]
print(f"{movie}: {len(rows)} frames over {rows[-1][0]:.2f} s")
if white:
    after = next((t for t, _ in rows if t > white[-1]), None)
    print(f"flash: {len(white)} frame(s) from {white[0]:.3f} s to {white[-1]:.3f} s"
          + (f", next frame {after:.3f} s" if after is not None else ""))
    if bpm > 0:
        print(f"beat 0 at {white[0] + 2 * 60 / bpm:.3f} s ({bpm:g} BPM)")
else:
    print("flash: NOT FOUND")
gap = max(((rows[i][0] - rows[i - 1][0], rows[i - 1][0]) for i in range(1, len(rows))), default=(0, 0))
print(f"longest stretch with no frames: {gap[0]:.2f} s, from {gap[1]:.2f} s")
sys.exit(0 if white else 1)
EOF
