#!/usr/bin/env bash
# Raw frames for the store screenshots: the app on the demo library, one PNG per line of shots.txt.
#
#   Tools/storeshots/capture.sh [--no-build] [--device phone|phonemax|ipad|mac|duo]... [--only NAME[,NAME...]]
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
  # "phonemax" (the 6.9" iPhone, 1320 x 2868, on starhop-shots-max) takes the phone's own lines, but not the site's.
  if [[ $device == phone && $name != site-* ]]; then
    want_max=1
    if (( ${#devices[@]} )); then
      want_max=0; for d in "${devices[@]}"; do [[ $d == phonemax ]] && want_max=1; done
    fi
    (( want_max )) && routes+=("phonemax|$name|$wait|$args")
  fi
  if (( ${#devices[@]} )); then
    match=0; for d in "${devices[@]}"; do [[ $d == "$device" ]] && match=1; done
    (( match )) || continue
  fi
  routes+=("$device|$name|$wait|$args")
done < "${SHOTS_FILE:-$here/shots.txt}"
[[ ${#routes[@]} -gt 0 ]] || { log "no shots to take"; exit 2; }

# Read Screenshots' frames read pictures of the demo library's made-up songs (page_sources.py): draw them first.
if [[ " ${routes[*]} " == *StarhopReadScreenshots* ]]; then
  /usr/bin/python3 "$here/page_sources.py" "$ss_build_dir/sources" || { log "page_sources.py failed"; exit 1; }
fi

# "banner" lines run on the phone simulator (the sky banner renders in the app and quits; see App/Debug/SkyBanner.swift).
has_device() { local r; for r in "${routes[@]}"; do [[ ${r%%|*} == "$1" ]] && return 0; done; return 1; }
has_phone_work() { has_device phone || has_device banner || has_device phonemax; }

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
    phonemax) echo "1320 2868" ;;
    ipad) echo "2064 2752" ;;
    mac) echo "2880 1800" ;;
    duo) echo "2007 2853" ;;
  esac
}

check_size() {   # check_size <device> <png> [name]: a "-booth" frame is landscape
  local want got
  want=$(expected_size "$1")
  [[ ${3:-} == site-booth* ]] && want="${want#* } ${want% *}"
  # The Mac's Booth window opens at its own size (1280x800 points), not the main window's.
  [[ $1 == mac && ${3:-} == *booth ]] && want="2560 1600"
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
  # The first launch after a boot is slow, and a Booth launch that starts too early never opens the Booth (the frame
  # is then the empty Star Map): one throwaway launch first.
  tmo 60 xcrun simctl launch "$udid" "$ss_bundle" -StarhopAppearance dark -StarhopNoTips YES -StarhopDemoStore YES >/dev/null 2>&1 || true
  sleep 8
  tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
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
# Window mode: the app (a Debug build, CODE_SIGN_IDENTITY=-, sandboxed) writes its window's number after a delay
# (App/Debug/WindowSnapshot.swift) and `screencapture -l` takes that one window from the window server, Liquid
# Glass and the sidebar included, whatever is over it. It needs Screen Recording for whoever runs this and, with the
# screen locked or asleep, may come back empty: then the first shot says so and the run goes to snapshot mode.
# Snapshot mode (or MAC_MODE=snapshot): the app draws its own window into a PNG (-StarhopSnapshot). It needs no
# screen, but it can't draw the Liquid Glass (the sidebar comes out blank, the toolbar flat) and the Star Map's
# Canvas comes out as it was first drawn, so a snapshot is a layout stand-in, never a store picture: its frames go
# to raw/mac-snapshot/, not raw/mac/, and the composer doesn't make a Mac set from them.
mac_one_shot() {   # mac_one_shot <name> <mode> <wait> <png> <args...>
  local name=$1 mode=$2 wait=$3 png=$4; shift 4
  local container="$HOME/Library/Containers/$ss_bundle/Data"
  local binary="$ss_mac_app/Contents/MacOS/Starhop"
  local size=(-StarhopWindowSize 1440x900)
  [[ " $* " == *" -StarhopWindowSize "* ]] && size=()
  local common=(-ApplePersistenceIgnoreState YES -StarhopAppearance dark -StarhopNoTips YES -StarhopDemoStore YES -StarhopPro pro)
  rm -f "$png"
  if [[ $mode == snapshot ]]; then
    local inside="$container/tmp/snapshot-$name.png"
    rm -f "$inside"
    tmo 90 "$binary" "${common[@]}" -sidebarVisibility hidden ${size[@]+"${size[@]}"} -StarhopSnapshotDelay "$wait" \
      -StarhopSnapshot "$inside" "$@" >/dev/null 2>&1 || true
    [[ -f $inside ]] && mv "$inside" "$png"
  else
    local id_file="$container/tmp/starhop-window-id-$name.txt"
    rm -f "$id_file"
    "$binary" "${common[@]}" ${size[@]+"${size[@]}"} -StarhopSnapshotDelay "$wait" -StarhopSnapshotWindowID "$id_file" "$@" >/dev/null 2>&1 &
    local pid=$! t=0
    until [[ -s $id_file ]] || (( t >= (wait + 25) * 2 )); do sleep 0.5; t=$((t + 1)); done
    if [[ -s $id_file ]]; then
      sleep 2
      tmo 30 screencapture -x -o -l "$(cat "$id_file")" "$png" || true
    fi
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  [[ -f $png ]]
}

shoot_mac_device() {
  local container="$HOME/Library/Containers/$ss_bundle/Data"
  local binary="$ss_mac_app/Contents/MacOS/Starhop"
  [[ -x $binary ]] || { log "no Mac build at $binary; skipping the Mac"; return 0; }
  local mode=${MAC_MODE:-window}
  if [[ ! -d $container ]]; then
    # The first launch makes the sandbox container.
    "$binary" -ApplePersistenceIgnoreState YES >/dev/null 2>&1 &
    local first=$!
    sleep 4
    kill "$first" 2>/dev/null || true
    wait "$first" 2>/dev/null || true
  fi
  ss_install_demo "$container"
  mkdir -p "$container/tmp"
  local route name wait args first_shot=1
  for route in "${routes[@]}"; do
    [[ ${route%%|*} == mac ]] || continue
    IFS='|' read -r _ name wait args <<<"$route"
    local words=()
    eval "words=($args)"
    local dir="$ss_raw/mac"
    [[ $mode == snapshot ]] && dir="$ss_raw/mac-snapshot"
    mkdir -p "$dir"
    local png="$dir/$name.png"
    if [[ $mode == snapshot && " $args " == *" -StarhopMapMode "* ]]; then
      log "mac/$name: the Star Map's canvas can't be snapshotted; not taken"
      continue
    fi
    mac_one_shot "$name" "$mode" "${wait:-6}" "$png" ${words[@]+"${words[@]}"}
    if (( first_shot )) && [[ $mode == window ]]; then
      first_shot=0
      # A window capture that came back empty (the screen locked or asleep, or no Screen Recording): a PNG that small
      # holds no window.
      if [[ ! -f $png || $(stat -f %z "$png") -lt 200000 ]]; then
        log "the Mac's window couldn't be captured (the screen is locked or asleep, or Screen Recording isn't allowed); using snapshot mode, whose frames are stand-ins in build/storeshots/raw/mac-snapshot"
        rm -f "$png"; mode=snapshot; dir="$ss_raw/mac-snapshot"; mkdir -p "$dir"; png="$dir/$name.png"
        if [[ " $args " == *" -StarhopMapMode "* ]]; then continue; fi
        mac_one_shot "$name" snapshot "${wait:-6}" "$png" ${words[@]+"${words[@]}"}
      fi
    fi
    echo "$mode" > "$ss_raw/mac/MODE.txt" 2>/dev/null || { mkdir -p "$ss_raw/mac"; echo "$mode" > "$ss_raw/mac/MODE.txt"; }
    if [[ -f $png ]] && check_size mac "$png" "$name"; then
      echo "$png"
    else
      [[ $mode == snapshot ]] || failures=$((failures + 1))
    fi
  done
}

has_phone_work && shoot_ios_device phone starhop-shots
has_device phonemax && shoot_ios_device phonemax starhop-shots-max
has_device ipad && shoot_ios_device ipad starhop-ipad13
has_device duo && shoot_ios_device duo starhop-duo
has_device mac && shoot_mac_device

(( failures == 0 )) || { log "$failures shot(s) failed"; exit 1; }
