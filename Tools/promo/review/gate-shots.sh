#!/usr/bin/env bash
# The art director's gate shots on the demo store: one PNG per route line, from any checkout's Debug build.
#
#   CHECKOUT=<worktree> Tools/promo/review/gate-shots.sh [--only NAME[,NAME...]] <routes.txt> <out dir>
#
# A route line is `device|name|launch arguments`. Only the first two bars split, so arguments may carry their own
# (`-StarhopBoothDemoSongs "Golden Mile|Tidewater"`). Lines starting with # are skipped. WAIT=<seconds> on a line's
# own, as `device|name|WAIT=14 -Starhop...`, overrides the default wait (WAIT in the environment, 9). FILE=<name.png>
# (after any WAIT=) is for the flags that write a picture into the app's tmp folder and quit (-StarhopShareCard,
# -StarhopSkyBanner): it waits up to twice the wait for that file and copies it out as <device>-<name>.png.
#
# device is phone (starhop-shots, the 17 Pro), max (starhop-shots-max), ipad (starhop-ipad13, 27.2), ipad11
# (starhop-ipad, 26.5) or duo (starhop-duo). Each simulator shoots in the orientation and posture it was left in:
# turn it first with the iOS Simulator tool (rotate, set_posture) and check the sizes this prints. The Duo has two
# displays, so its screenshot names one: DUO_DISPLAY=3 (the inner screen, 2007x2853, open or half open; the default)
# or 1 (the outer, 1398x2034, closed). `xcrun simctl io <udid> screenshot x.png` with no display lists them.
#
# It uses CHECKOUT's Tools/storeshots/lib.sh: the shared lock (build/shots.lock in the main checkout, one device
# at a time), booting and holding the simulator, the demo library and covers. It doesn't build: build the checkout
# first (its build/DerivedData). Per device it installs, makes one throwaway launch and waits until the app has
# read the demo library (the first launch after an install came up as the empty library's welcome on 2026-12-01),
# then shoots each line with -StarhopDemoStore YES -StarhopNoTips YES -StarhopPro pro -StarhopAppearance dark.
# PRO=free (or lifetime, lapsed) shoots that plan instead of Pro, and APPEARANCE=light the light appearance: a
# line can't, since the first of a flag wins.
# DEMO_JSON=<file> swaps the demo library for another made from it (edge cases: a 20-song set, a song with no key).
# Never Nick's library: for @seed routes use Tools/shots/shoot.sh, gate only.
set -uo pipefail
checkout=${CHECKOUT:?set CHECKOUT to the worktree whose build to shoot}
source "$checkout/Tools/storeshots/lib.sh"
trap 'ss_release' EXIT
trap 'exit 130' INT TERM

only=""
[[ ${1:-} == --only ]] && { only=",$2,"; shift 2; }
routes_file=${1:?routes file}; out=${2:?out dir}
mkdir -p "$out"
[[ -d $ss_ios_app ]] || { log "no iOS Debug build at $ss_ios_app; build $checkout first"; exit 1; }

simulator() {
  case $1 in
    phone) echo starhop-shots ;; max) echo starhop-shots-max ;; ipad) echo starhop-ipad13 ;;
    ipad11) echo starhop-ipad ;; duo) echo starhop-duo ;; *) return 1 ;;
  esac
}

devices=(); lines=()
while IFS= read -r line || [[ -n $line ]]; do
  [[ -z ${line// } || $line == \#* ]] && continue
  device=${line%%|*}; rest=${line#*|}; name=${rest%%|*}
  [[ -n $only && $only != *",$name,"* ]] && continue
  simulator "$device" >/dev/null || { log "unknown device in: $line"; exit 2; }
  lines+=("$line")
  [[ " ${devices[*]-} " == *" $device "* ]] || devices+=("$device")
done < "$routes_file"
(( ${#lines[@]} )) || { log "no routes"; exit 2; }

common=(-StarhopDemoStore YES -StarhopNoTips YES -StarhopPro "${PRO:-pro}" -StarhopAppearance "${APPEARANCE:-dark}")
# NO_DEMO=1 leaves the demo store off, for onboarding (-StarhopOnboarding never shows with it); the app opens on
# whatever library the simulator holds, so give such lines only flags that don't need songs.
[[ -n ${NO_DEMO:-} ]] && common=(-StarhopNoTips YES -StarhopPro "${PRO:-pro}" -StarhopAppearance "${APPEARANCE:-dark}")
failures=0
for device in "${devices[@]}"; do
  simname=$(simulator "$device"); udid=$(ss_udid "$simname")
  [[ -n $udid ]] || { log "no simulator named $simname"; failures=$((failures + 1)); continue; }
  ss_lock_acquire || exit 1
  ss_boot "$udid" || { log "couldn't boot $simname"; ss_release; failures=$((failures + 1)); continue; }
  container=$(tmo 60 xcrun simctl get_app_container "$udid" "$ss_bundle" data)
  ss_install_demo "$container"
  [[ -n ${DEMO_JSON:-} ]] && cp "$DEMO_JSON" "$container/tmp/StarhopDemo/Starhop Demo.segue.json"
  # The throwaway launch: give it time to read the demo library, so the first real shot isn't the welcome.
  tmo 60 xcrun simctl launch "$udid" "$ss_bundle" "${common[@]}" >/dev/null 2>&1 || true
  sleep "${FIRST_WAIT:-15}"
  tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
  sleep 2
  for line in "${lines[@]}"; do
    [[ ${line%%|*} == "$device" ]] || continue
    rest=${line#*|}; name=${rest%%|*}; args=${rest#*|}
    wait=${WAIT:-9}
    if [[ $args == WAIT=* ]]; then wait=${args%% *}; wait=${wait#WAIT=}; args=${args#* }; fi
    file=""
    if [[ $args == FILE=* ]]; then file=${args%% *}; file=${file#FILE=}; args=${args#* }; fi
    words=(); eval "words=($args)"
    png="$out/$device-$name.png"; rm -f "$png"
    if [[ -n $file ]]; then
      made="$container/tmp/$file"; rm -f "$made"
      tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
      tmo 60 xcrun simctl launch "$udid" "$ss_bundle" "${common[@]}" ${words[@]+"${words[@]}"} >/dev/null
      n=0; until [[ -s $made ]] || (( n >= wait * 4 )); do sleep 0.5; n=$((n + 1)); done
      sleep 1
      if [[ -s $made ]]; then cp "$made" "$png"; echo "$png $(sips -g pixelWidth -g pixelHeight "$png" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w"x"h}')"
      else log "no $file from $device/$name"; failures=$((failures + 1)); fi
      tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
      continue
    fi
    tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
    tmo 60 xcrun simctl launch "$udid" "$ss_bundle" "${common[@]}" ${words[@]+"${words[@]}"} >/dev/null
    sleep "$wait"
    display=(); [[ $device == duo ]] && display=(--display="${DUO_DISPLAY:-3}")
    tmo 60 xcrun simctl io "$udid" screenshot ${display[@]+"${display[@]}"} "$png" >/dev/null 2>&1
    tmo 30 xcrun simctl terminate "$udid" "$ss_bundle" >/dev/null 2>&1 || true
    if [[ -s $png ]]; then
      echo "$png $(sips -g pixelWidth -g pixelHeight "$png" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w"x"h}')"
    else
      log "no frame for $device/$name"; failures=$((failures + 1))
    fi
  done
  ss_release
done
exit $(( failures > 0 ))
