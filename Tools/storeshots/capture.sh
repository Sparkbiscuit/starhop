#!/usr/bin/env bash
# Raw frames for the store screenshots: the app on the demo library, one PNG per line of shots.txt.
#
#   Tools/storeshots/capture.sh [--no-build] [--device phone|ipad|mac|duo]... [--only NAME[,NAME...]]
#
# Output: build/storeshots/raw/<device>/<nn>-<slug>.png (gitignored). With no --device it shoots every device
# shots.txt has lines for; a device that can't be shot (the Mac locked, no Duo hinge) is skipped with a line
# saying why, and the run goes on. Exit 1 only if a shot that was tried failed.
#
# What it does, per device (one at a time: the lock and the two-simulator cap, see lib.sh):
#   - draws the demo library and covers if they're stale (demo/make_demo.py, demo/make_covers.swift);
#   - builds Debug (iOS Simulator, or the Mac with CODE_SIGN_IDENTITY=-) into build/DerivedData;
#   - boots the simulator by UDID under the shots lock, sets the 9:41 full-battery status bar and dark mode,
#     installs, copies the demo folder into the app's tmp folder, and for each shot launches the app with
#     -StarhopDemoStore YES plus the shot's arguments, waits, takes the screenshot, quits the app;
#   - shuts the simulator down and gives the lock back before the next device.
# The Mac is the real app window captured with screencapture (Liquid Glass and the sidebar are the window
# server's), so it needs the screen awake and nothing over the window.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$here/lib.sh"
trap 'ss_release' EXIT
trap 'exit 130' INT TERM

build=1
only=""
devices=()
while [[ $# -gt 0 ]]; do
  case $1 in
    --no-build) build=0; shift ;;
    --only) only=",$2,"; shift 2 ;;
    --device) devices+=("$2"); shift 2 ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    *) log "unknown option $1"; exit 2 ;;
  esac
done

# --- Routes: device|name|wait|args ----------------------------------------------------------------------
routes=()
while IFS= read -r line || [[ -n $line ]]; do
  [[ -z ${line// } || $line == \#* ]] && continue
  IFS='|' read -r device name wait args <<<"$line"
  [[ -n $only && $only != *",$name,"* ]] && continue
  if (( ${#devices[@]} )); then
    match=0; for d in "${devices[@]}"; do [[ $d == "$device" ]] && match=1; done
    (( match )) || continue
  fi
  routes+=("$device|$name|$wait|$args")
done < "$here/shots.txt"
[[ ${#routes[@]} -gt 0 ]] || { log "no shots to take"; exit 2; }

# "banner" lines run on the phone simulator (the sky banner renders in the app and quits; see App/Debug/SkyBanner.swift).
has_device() { local r; for r in "${routes[@]}"; do [[ ${r%%|*} == "$1" ]] && return 0; done; return 1; }
has_phone_work() { has_device phone || has_device banner; }

# --- Demo library, project and build ---------------------------------------------------------------------
ss_make_demo
if (( build )); then
  (cd "$ss_root" && xcodegen generate --spec project.yml --quiet) || { log "xcodegen failed"; exit 1; }
  mkdir -p "$ss_root/build"
  if has_phone_work || has_device ipad || has_device duo; then
    log "building for the iOS Simulator"
    tmo 1500 xcodebuild build -project "$ss_root/Starhop.xcodeproj" -scheme Starhop -configuration Debug \
      -destination 'generic/platform=iOS Simulator' -derivedDataPath "$ss_derived" \
      COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO > "$ss_root/build/storeshots-ios-build.log" 2>&1 \
      || { log "iOS build failed: $ss_root/build/storeshots-ios-build.log"; exit 1; }
  fi
  if has_device mac; then
    log "building for the Mac"
    tmo 1500 xcodebuild build -project "$ss_root/Starhop.xcodeproj" -scheme Starhop -configuration Debug \
      -destination 'platform=macOS' -derivedDataPath "$ss_derived" \
      COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGN_IDENTITY=- > "$ss_root/build/storeshots-mac-build.log" 2>&1 \
      || { log "Mac build failed: $ss_root/build/storeshots-mac-build.log"; exit 1; }
  fi
fi

failures=0

# Pixel size a device's raw frame must have; a shot that comes out otherwise is a failure.
expected_size() {
  case $1 in
    phone) echo "1206 2622" ;;
    ipad) echo "2064 2752" ;;
    mac) echo "2880 1800" ;;
    duo) echo "2007 2853" ;;
  esac
}

check_size() {   # check_size <device> <png> [name]: a "-booth" frame is landscape
  local want got
  want=$(expected_size "$1")
  [[ ${3:-} == site-booth* ]] && want="${want#* } ${want% *}"
  got=$(sips -g pixelWidth -g pixelHeight "$2" 2>/dev/null | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w" "h}')
  if [[ $got != "$want" ]]; then
    log "$2 is ${got/ /x}, wanted ${want/ /x}"
    return 1
  fi
}

# --- iOS: one simulator at a time ------------------------------------------------------------------------
shoot_ios_device() {   # shoot_ios_device <device> <simulator name>
  local device=$1 simname=$2 udid route name wait args container
  udid=$(ss_udid "$simname")
  [[ -n $udid ]] || { log "no simulator named $simname; skipping $device"; return 0; }
  ss_lock_acquire || { failures=$((failures + 1)); return; }
  if ! ss_boot "$udid"; then
    log "couldn't boot $simname"; failures=$((failures + 1)); ss_release; return
  fi
  container=$(tmo 60 xcrun simctl get_app_container "$udid" "$ss_bundle" data)
  ss_install_demo "$container"
  mkdir -p "$ss_raw/$device"
  for route in "${routes[@]}"; do
    local kind=${route%%|*}
    [[ $kind == "$device" || ( $device == phone && $kind == banner ) ]] || continue
    IFS='|' read -r _ name wait args <<<"$route"
    local words=()
    eval "words=($args)"
    tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
    if [[ $kind == banner ]]; then
      # The app writes <name>.png into its tmp folder and quits; wait for it, then take it out.
      local png="$ss_raw/banner/$name.png" made="$container/tmp/$name.png"
      mkdir -p "$ss_raw/banner"
      rm -f "$png" "$made"
      tmo 60 xcrun simctl launch "$udid" "$ss_bundle" -StarhopAppearance dark -StarhopNoTips YES \
        -StarhopDemoStore YES -StarhopPro pro -StarhopSkyBanner "$name.png" ${words[@]+"${words[@]}"} >/dev/null
      local t=0
      until [[ -s $made ]] || (( t >= ${wait:-60} * 2 )); do sleep 0.5; t=$((t + 1)); done
      sleep 1
      [[ -s $made ]] && cp "$made" "$png"
      tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
      if [[ -s $png ]]; then echo "$png"; else log "no banner for $name"; failures=$((failures + 1)); fi
      continue
    fi
    local png="$ss_raw/$device/$name.png"
    rm -f "$png"
    tmo 60 xcrun simctl launch "$udid" "$ss_bundle" -StarhopAppearance dark -StarhopNoTips YES \
      -StarhopDemoStore YES -StarhopPro pro ${words[@]+"${words[@]}"} >/dev/null
    sleep "${wait:-9}"
    tmo 60 xcrun simctl io "$udid" screenshot "$png" >/dev/null 2>&1
    tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
    if [[ -f $png ]] && check_size "$device" "$png" "$name"; then
      echo "$png"
    else
      log "no good frame for $device/$name"; failures=$((failures + 1))
    fi
  done
  ss_release
}

# --- The Mac: the real app window ----------------------------------------------------------------------------
# Live mode (the screen awake and unlocked): the app (a Debug build, CODE_SIGN_IDENTITY=-, sandboxed) comes to
# the front after a delay and writes its window's rect and whether it is in front (App/Debug/WindowSnapshot.swift);
# screencapture then takes what's on screen there, Liquid Glass and the sidebar included, and the shot is thrown
# away if anything covered the window.
# Snapshot mode (the screen locked, or MAC_MODE=snapshot): the app draws its own window into a PNG (-StarhopSnapshot).
# It needs no screen, but it can't draw the window server's Liquid Glass, so the toolbar and sidebar come out
# flatter than the real thing. The run says which mode it used; the Mac set from snapshot mode is a stand-in.
mac_screen_locked() { ioreg -n Root -d 1 2>/dev/null | grep -q 'CGSSessionScreenIsLocked"=Yes'; }

shoot_mac_device() {
  local container="$HOME/Library/Containers/$ss_bundle/Data"
  local binary="$ss_mac_app/Contents/MacOS/Starhop"
  [[ -x $binary ]] || { log "no Mac build at $binary; skipping the Mac"; return 0; }
  local mode=live
  if [[ ${MAC_MODE:-} == snapshot ]] || mac_screen_locked; then mode=snapshot; fi
  log "the Mac set, in $mode mode"
  if [[ ! -d $container ]]; then
    # The first launch makes the sandbox container.
    "$binary" -ApplePersistenceIgnoreState YES >/dev/null 2>&1 &
    local first=$!
    sleep 4
    kill "$first" 2>/dev/null || true
    wait "$first" 2>/dev/null || true
  fi
  ss_install_demo "$container"
  mkdir -p "$ss_raw/mac" "$container/tmp"
  echo "$mode" > "$ss_raw/mac/MODE.txt"
  local route name wait args
  for route in "${routes[@]}"; do
    [[ ${route%%|*} == mac ]] || continue
    IFS='|' read -r _ name wait args <<<"$route"
    local words=()
    eval "words=($args)"
    local png="$ss_raw/mac/$name.png"
    rm -f "$png"
    local size=(-StarhopWindowSize 1440x900)
    [[ " $args " == *" -StarhopWindowSize "* ]] && size=()
    local common=(-ApplePersistenceIgnoreState YES -StarhopAppearance dark -StarhopNoTips YES -StarhopDemoStore YES -StarhopPro pro)
    local ok=0
    if [[ $mode == snapshot ]]; then
      local inside="$container/tmp/snapshot-$name.png"
      rm -f "$inside"
      tmo 90 "$binary" "${common[@]}" ${size[@]+"${size[@]}"} -StarhopSnapshotDelay "${wait:-6}" -StarhopSnapshot "$inside" \
        ${words[@]+"${words[@]}"} >/dev/null 2>&1 || true
      [[ -f $inside ]] && mv "$inside" "$png" && ok=1
    else
      local rect_file="$container/tmp/starhop-window-rect.txt"
      rm -f "$rect_file" "$rect_file.front"
      "$binary" "${common[@]}" ${size[@]+"${size[@]}"} -StarhopSnapshotDelay "${wait:-6}" -StarhopSnapshotRectFile "$rect_file" \
        ${words[@]+"${words[@]}"} >/dev/null 2>&1 &
      local pid=$! t=0
      until [[ -s $rect_file ]] || (( t >= (${wait:-6} + 25) * 2 )); do sleep 0.5; t=$((t + 1)); done
      front() { [[ $(cat "$rect_file.front" 2>/dev/null) == 1 ]]; }
      if [[ $(cat "$rect_file" 2>/dev/null) == obscured ]]; then
        log "the window wasn't in front for mac/$name; no shot taken"
      elif [[ -s $rect_file ]] && front; then
        tmo 30 screencapture -x -R "$(cat "$rect_file")" "$png" || true
        sleep 0.3
        if front; then ok=1; else rm -f "$png"; log "the window was covered while mac/$name was taken; shot deleted"; fi
      else
        log "no window in front for mac/$name"
      fi
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
    if (( ok )) && [[ -f $png ]] && check_size mac "$png"; then echo "$png"; else failures=$((failures + 1)); fi
  done
}

has_phone_work && shoot_ios_device phone starhop-shots
has_device ipad && shoot_ios_device ipad starhop-ipad13
has_device duo && shoot_ios_device duo starhop-duo
has_device mac && shoot_mac_device

(( failures == 0 )) || { log "$failures shot(s) failed"; exit 1; }
