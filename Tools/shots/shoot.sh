#!/usr/bin/env bash
# Screenshots of the app on starhop-phone, starhop-ipad and the Mac, from route files.
#
#   Tools/shots/shoot.sh [--no-build] [--only NAME[,NAME...]] [ROUTE_FILE...]
#
# With no route files it shoots every Tools/shots/routes/*.txt. Each line of a route file is one shot:
#
#   device|name|appearance|launch arguments
#
# device is phone, ipad, duo (starhop-duo, the iPhone Duo) or mac; the simulators take the orientation and the
# Duo the posture they were last left in, so turn them first (the iOS Simulator tool's rotate and set_posture,
# on a simulator booted before the run, which then leaves it booted) and check each PNG's size. Appearance is
# dark or light, and "+contrast" (dark+contrast) turns on
# Increase Contrast for that shot (iOS only; the Mac's is a system setting, left alone). In the arguments,
# @seed stands for the seed's
# file name (copied into the app's tmp folder first, so `-StarhopImport @seed` imports it). The seed is
# Nick's enriched library, "DJ notes.enriched.segue.json", from this checkout or the main one (SEED=path
# overrides). Shots land in shots/<route file name>/<device>-<name>.png (gitignored), or under OUT=dir
# instead of shots/. WAIT=seconds sets how long an iOS shot waits after launch (default 6); MAC_DELAY the
# Mac's (default 4).
#
# It builds Debug for the iOS Simulator and the Mac from the checkout it lives in, boots the simulators
# its routes need by UDID, holds each with a process naming its UDID (Lagoon Air's foreman shuts down
# any simulator nothing names), sets a 9:41 status bar and the appearance, installs, shoots, then shuts
# down what it booted. A lock (build/shots.lock in the main checkout) keeps two checkouts from shooting
# at once; it waits up to 20 minutes for it. The Mac app is sandboxed, so the seed goes through its
# container; it comes to the front for a moment, reports its window's rect, and `screencapture -R` takes
# the picture, since drawing the window in-process misses Liquid Glass.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
main=/Users/nichris/Desktop/Starhop
lock="$main/build/shots.lock"
bundle=com.christoforakis.starhop
phone=16978616-FE5B-4E2B-86A1-6424881BDB02
ipad=8A72D81A-4960-4AC0-928A-0FC4659641D7
duo=CFDDDA22-E561-4A10-954A-D4F2ACF4E9EE
derived="$root/build/DerivedData"
ios_app="$derived/Build/Products/Debug-iphonesimulator/Starhop.app"
mac_app="$derived/Build/Products/Debug/Starhop.app"
mac_container="$HOME/Library/Containers/$bundle/Data"
wait_ios=${WAIT:-6}
mac_delay=${MAC_DELAY:-4}
out_root=${OUT:-$root/shots}

# A time limit that stops the command and everything it started; perl alarm stopped only xcodebuild
# and could leave its compilers running (docs/lessons.md, 2026-11-18).
tmo() { /Users/nichris/Desktop/Starhop/Tools/time-limit.sh "$@"; }
log() { printf '%s\n' "$*" >&2; }

build=1
only=""
files=()
while [[ $# -gt 0 ]]; do
  case $1 in
    --no-build) build=0; shift ;;
    --only) only=",$2,"; shift 2 ;;
    -h|--help) sed -n '2,26p' "$0"; exit 0 ;;
    *) files+=("$1"); shift ;;
  esac
done
if [[ ${#files[@]} -eq 0 ]]; then
  for f in "$here"/routes/*.txt; do files+=("$f"); done
fi

seed=${SEED:-}
if [[ -z $seed ]]; then
  for candidate in "$root/DJ notes.enriched.segue.json" "$main/DJ notes.enriched.segue.json"; do
    [[ -f $candidate ]] && { seed=$candidate; break; }
  done
fi

# --- Routes -------------------------------------------------------------------------------------------
routes=()
need_phone=0; need_ipad=0; need_duo=0; need_mac=0
for file in "${files[@]}"; do
  [[ -f $file ]] || { log "no route file $file"; exit 2; }
  group=$(basename "$file" .txt)
  while IFS= read -r line || [[ -n $line ]]; do
    [[ -z ${line// } || $line == \#* ]] && continue
    IFS='|' read -r device name appearance args <<<"$line"
    [[ -n $only && $only != *",$name,"* ]] && continue
    case $device in
      phone) need_phone=1 ;;
      ipad) need_ipad=1 ;;
      duo) need_duo=1 ;;
      mac) need_mac=1 ;;
      *) log "unknown device '$device' in $file"; exit 2 ;;
    esac
    routes+=("$group|$device|$name|$appearance|$args")
  done < "$file"
done
[[ ${#routes[@]} -gt 0 ]] || { log "no routes to shoot"; exit 2; }
for route in "${routes[@]}"; do
  if [[ $route == *"@seed"* && -z $seed ]]; then log "a route needs the seed and there's none (set SEED=path)"; exit 2; fi
done

# --- Lock, and cleanup on the way out -----------------------------------------------------------------
mkdir -p "$main/build"
waited=0
until mkdir "$lock" 2>/dev/null; do
  # A holder that died without freeing the lock leaves it behind: take it over (2026-11-17).
  holder_pid=$(cat "$lock/pid" 2>/dev/null || true)
  if [[ -n "$holder_pid" ]] && ! kill -0 "$holder_pid" 2>/dev/null; then
    log "the lock's holder (pid $holder_pid) is gone; taking the lock"
    rm -rf "$lock"
    continue
  fi
  (( waited == 0 )) && log "waiting for $lock (held by pid $(cat "$lock/pid" 2>/dev/null || echo '?'))"
  sleep 10; waited=$((waited + 10))
  (( waited >= 1200 )) && { log "gave up after 20 minutes waiting for the lock"; exit 1; }
done
echo $$ > "$lock/pid"
holders=()
booted=()
cleanup() {
  for udid in ${booted[@]+"${booted[@]}"}; do
    tmo 60 xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    log "shut down $udid"
  done
  for pid in ${holders[@]+"${holders[@]}"}; do
    kill "$pid" 2>/dev/null || true
  done
  rm -rf "$lock"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# --- Build ----------------------------------------------------------------------------------------------
if (( build )); then
  mkdir -p "$root/build"
  # The project is generated and untracked, and goes stale when a merge adds files (2026-11-18).
  (cd "$root" && xcodegen generate --spec project.yml --quiet) || { log "xcodegen failed"; exit 1; }
  if (( need_phone || need_ipad || need_duo )); then
    log "building for the iOS Simulator"
    tmo 1500 xcodebuild build -project "$root/Starhop.xcodeproj" -scheme Starhop -configuration Debug \
      -destination 'generic/platform=iOS Simulator' -derivedDataPath "$derived" \
      COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO > "$root/build/shots-ios-build.log" 2>&1 \
      || { log "iOS build failed: $root/build/shots-ios-build.log"; exit 1; }
  fi
  if (( need_mac )); then
    log "building for the Mac"
    tmo 1500 xcodebuild build -project "$root/Starhop.xcodeproj" -scheme Starhop -configuration Debug \
      -destination 'platform=macOS' -derivedDataPath "$derived" \
      COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGN_IDENTITY=- > "$root/build/shots-mac-build.log" 2>&1 \
      || { log "Mac build failed: $root/build/shots-mac-build.log"; exit 1; }
  fi
fi

# --- Simulators -----------------------------------------------------------------------------------------
is_booted() { xcrun simctl list devices booted | grep -q "$1"; }

boot() {   # boot <udid>: hold it, boot it, clean status bar, install
  local udid=$1
  perl -e 'sleep 3600' "$udid" &
  holders+=($!)
  if ! is_booted "$udid"; then
    local t=0
    while (( $(xcrun simctl list devices booted | grep -c '(Booted)') >= 4 )); do
      (( t == 0 )) && log "four simulators are booted machine-wide; waiting"
      sleep 15; t=$((t + 15))
      (( t >= 900 )) && { log "still four booted after 15 minutes"; exit 1; }
    done
    tmo 120 xcrun simctl boot "$udid"
    booted+=("$udid")
  fi
  tmo 300 xcrun simctl bootstatus "$udid" -b >/dev/null
  tmo 60 xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true
  tmo 300 xcrun simctl install "$udid" "$ios_app"
}

shoot_ios() {   # shoot_ios <udid> <out png> <appearance[+contrast]> <args...>
  local udid=$1 png=$2 appearance=${3%+contrast} contrast=disabled
  [[ $3 == *+contrast ]] && contrast=enabled
  shift 3
  tmo 60 xcrun simctl ui "$udid" appearance "$appearance" || true
  tmo 60 xcrun simctl ui "$udid" increase_contrast "$contrast" >/dev/null 2>&1 || true
  tmo 30 xcrun simctl terminate "$udid" "$bundle" >/dev/null 2>&1 || true
  if [[ -n $seed ]]; then
    local container
    container=$(tmo 60 xcrun simctl get_app_container "$udid" "$bundle" data)
    mkdir -p "$container/tmp"
    cp "$seed" "$container/tmp/"
  fi
  # Starhop Pro last, so a route's own -StarhopPro (free, lapsed) comes first and wins (DebugFlags).
  tmo 60 xcrun simctl launch "$udid" "$bundle" -StarhopAppearance "$appearance" -StarhopNoTips YES "$@" -StarhopPro pro >/dev/null
  sleep "$wait_ios"
  # The Duo has two screens, so simctl needs telling which: the inner one (primary-1, 2007x2853), where Booth's
  # tabletop, book and open layouts are; DUO_DISPLAY=primary takes the outer one, closed.
  local display=()
  [[ $udid == "$duo" ]] && display=(--display="${DUO_DISPLAY:-primary-1}")
  tmo 60 xcrun simctl io "$udid" screenshot ${display[@]+"${display[@]}"} "$png" >/dev/null 2>&1
  tmo 30 xcrun simctl terminate "$udid" "$bundle" >/dev/null 2>&1 || true
  [[ $contrast == enabled ]] && { tmo 60 xcrun simctl ui "$udid" increase_contrast disabled >/dev/null 2>&1 || true; }
  return 0
}

shoot_mac() {   # shoot_mac <out png> <appearance> <args...>
  local png=$1 appearance=${2%+contrast}; shift 2
  local binary="$mac_app/Contents/MacOS/Starhop"
  if [[ ! -d $mac_container ]]; then
    # The first launch makes the sandbox container.
    "$binary" -ApplePersistenceIgnoreState YES >/dev/null 2>&1 &
    local pid=$!
    sleep 4
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  mkdir -p "$mac_container/tmp"
  [[ -n $seed ]] && cp "$seed" "$mac_container/tmp/"
  local rect_file="$mac_container/tmp/starhop-window-rect.txt"
  rm -f "$rect_file" "$rect_file.front"
  # The app comes to the front after the delay and writes its window's rect; screencapture then takes
  # what the window server draws there (Liquid Glass and sheets included), and the app is stopped by PID.
  # 1280x800 unless the route sets its own size: the first -StarhopWindowSize on the line wins.
  local size=(-StarhopWindowSize 1280x800)
  [[ " $* " == *" -StarhopWindowSize "* ]] && size=()
  "$binary" -ApplePersistenceIgnoreState YES -StarhopAppearance "$appearance" -StarhopNoTips YES ${size[@]+"${size[@]}"} \
    -StarhopSnapshotDelay "$mac_delay" -StarhopSnapshotRectFile "$rect_file" "$@" -StarhopPro pro >/dev/null 2>&1 &
  local pid=$! t=0
  until [[ -s $rect_file ]] || (( t >= (mac_delay + 20) * 2 )); do sleep 0.5; t=$((t + 1)); done
  local status=0
  # The app writes "obscured" instead of a rect when another app's window (or the Dock) covers its
  # window, and keeps <rect>.front at 1 only while nothing does. `screencapture -R` takes whatever is on
  # screen, so a shot is taken only when the window is in front, and thrown away if it wasn't still in
  # front just after: on 2026-11-18 a whole run caught Nick's own windows instead (docs/lessons.md).
  front() { [[ $(cat "$rect_file.front" 2>/dev/null) == 1 ]]; }
  if [[ $(cat "$rect_file" 2>/dev/null) == obscured ]]; then
    log "the window wasn't in front for $png; no shot taken"; status=1
  elif [[ -s $rect_file ]] && front; then
    tmo 30 screencapture -x -R "$(cat "$rect_file")" "$png" || status=1
    sleep 0.3
    if ! front; then
      rm -f "$png"; log "the window was covered while $png was taken; shot deleted"; status=1
    fi
  elif [[ -s $rect_file ]]; then
    log "the window wasn't in front for $png; no shot taken"; status=1
  else
    log "no window rect for $png"; status=1
  fi
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  return $status
}

(( need_phone )) && boot "$phone"
(( need_ipad )) && boot "$ipad"
(( need_duo )) && boot "$duo"

failures=0
seed_name=$(basename "${seed:-none}")
for route in "${routes[@]}"; do
  IFS='|' read -r group device name appearance args <<<"$route"
  out="$out_root/$group"
  mkdir -p "$out"
  png="$out/$device-$name.png"
  read -r -a words <<<"$args"
  argv=()
  for word in ${words[@]+"${words[@]}"}; do
    [[ $word == "@seed" ]] && argv+=("$seed_name") || argv+=("$word")
  done
  case $device in
    phone) shoot_ios "$phone" "$png" "$appearance" ${argv[@]+"${argv[@]}"} || failures=$((failures + 1)) ;;
    ipad) shoot_ios "$ipad" "$png" "$appearance" ${argv[@]+"${argv[@]}"} || failures=$((failures + 1)) ;;
    duo) shoot_ios "$duo" "$png" "$appearance" ${argv[@]+"${argv[@]}"} || failures=$((failures + 1)) ;;
    mac) shoot_mac "$png" "$appearance" ${argv[@]+"${argv[@]}"} || failures=$((failures + 1)) ;;
  esac
  [[ -f $png ]] && echo "$png"
done
(( failures == 0 )) || { log "$failures shot(s) failed"; exit 1; }
