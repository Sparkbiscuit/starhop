#!/usr/bin/env bash
# Shared by capture.sh and run.sh: paths, the shots lock, booting and holding a simulator, the demo folder.
# Source it; it has no effect on its own.
#
# The lock is the one Tools/shots/shoot.sh and Tools/verify.sh use (build/shots.lock in the MAIN checkout,
# shared by every worktree), so this pipeline waits its turn behind them and they wait behind it. It's held
# for one device at a time and released between devices (the 15-minute rule: nobody holds a simulator longer).

ss_here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ss_root=$(cd "$ss_here/../.." && pwd)
ss_main=/Users/nichris/Desktop/Starhop
ss_lock="$ss_main/build/shots.lock"
ss_bundle=com.christoforakis.starhop
ss_derived="$ss_root/build/DerivedData"
ss_ios_app="$ss_derived/Build/Products/Debug-iphonesimulator/Starhop.app"
ss_mac_app="$ss_derived/Build/Products/Debug/Starhop.app"
ss_build_dir="$ss_root/build/storeshots"
ss_raw="$ss_build_dir/raw"
ss_demo="$ss_here/demo"

# Simulators (created once, never deleted; HANDOFF.md). Looked up by name, then used by UDID.
ss_udid() { xcrun simctl list devices | grep -F "    $1 (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/'; }

tmo() { "$ss_main/Tools/time-limit.sh" "$@"; }
log() { printf '%s\n' "$*" >&2; }

# --- The lock ------------------------------------------------------------------------------------------
ss_holders=()
ss_booted=()
ss_have_lock=0

ss_lock_acquire() {
  (( ss_have_lock )) && return 0
  mkdir -p "$ss_main/build"
  local waited=0 holder_pid
  until mkdir "$ss_lock" 2>/dev/null; do
    # A holder that died without freeing the lock leaves it behind: take it over.
    holder_pid=$(cat "$ss_lock/pid" 2>/dev/null || true)
    if [[ -n "$holder_pid" ]] && ! kill -0 "$holder_pid" 2>/dev/null; then
      log "the lock's holder (pid $holder_pid) is gone; taking the lock"
      rm -rf "$ss_lock"
      continue
    fi
    (( waited == 0 )) && log "waiting for $ss_lock (held by pid $(cat "$ss_lock/pid" 2>/dev/null || echo '?'))"
    sleep 10; waited=$((waited + 10))
    (( waited >= 1800 )) && { log "gave up after 30 minutes waiting for the lock"; return 1; }
  done
  echo $$ > "$ss_lock/pid"
  ss_have_lock=1
}

# Shuts down what this run booted, stops its holders (by PID), and gives the lock back.
ss_release() {
  local udid pid
  for udid in ${ss_booted[@]+"${ss_booted[@]}"}; do
    tmo 60 xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    log "shut down $udid"
  done
  for pid in ${ss_holders[@]+"${ss_holders[@]}"}; do
    kill "$pid" 2>/dev/null || true
  done
  ss_booted=(); ss_holders=()
  if (( ss_have_lock )); then
    # Only a lock this process took: the pid file says who.
    [[ $(cat "$ss_lock/pid" 2>/dev/null) == "$$" ]] && rm -rf "$ss_lock"
    ss_have_lock=0
  fi
}

# --- Simulators ----------------------------------------------------------------------------------------
ss_is_booted() { xcrun simctl list devices booted | grep -q "$1"; }

# ss_boot <udid>: hold it (Lagoon Air's foreman shuts down any simulator no process names), boot it, clean
# the status bar (9:41, full battery, full bars), install the iOS build.
ss_boot() {
  local udid=$1
  perl -e 'sleep 3600' "$udid" &
  ss_holders+=($!)
  if ! ss_is_booted "$udid"; then
    local t=0
    while (( $(xcrun simctl list devices booted | grep -c '(Booted)') >= 4 )); do
      (( t == 0 )) && log "four simulators are booted machine-wide; waiting"
      sleep 15; t=$((t + 15))
      (( t >= 900 )) && { log "still four booted after 15 minutes"; return 1; }
    done
    tmo 120 xcrun simctl boot "$udid"
    ss_booted+=("$udid")
  fi
  tmo 300 xcrun simctl bootstatus "$udid" -b >/dev/null
  tmo 60 xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
  tmo 60 xcrun simctl ui "$udid" appearance dark >/dev/null 2>&1 || true
  # The keyboard's first-use tip ("Speed up your typing by sliding...") would cover a shot with the keyboard up.
  tmo 60 xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true >/dev/null 2>&1 || true
  tmo 60 xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences KeyboardDidShowGestureKeyboardIntroduction -bool true >/dev/null 2>&1 || true
  tmo 300 xcrun simctl install "$udid" "$ss_ios_app"
}

# --- The demo folder -----------------------------------------------------------------------------------
# The demo library and its covers, from make_demo.py and make_covers.swift (both idempotent). A new cover set
# only when covers.json or the generator changed, since the generator takes a while.
ss_make_demo() {
  mkdir -p "$ss_build_dir"
  python3 "$ss_demo/make_demo.py" >/dev/null
  local stamp="$ss_build_dir/covers.stamp" want
  want=$(cat "$ss_demo/covers.json" "$ss_demo/make_covers.swift" | shasum | cut -d' ' -f1)
  if [[ ! -f $stamp || $(cat "$stamp") != "$want" || $(ls "$ss_demo/covers" 2>/dev/null | wc -l) -lt 44 ]]; then
    log "drawing the covers"
    (cd "$ss_demo" && tmo 600 swift make_covers.swift >/dev/null)
    echo "$want" > "$stamp"
  fi
}

# ss_install_demo <data container>: the demo library and covers where the app's DemoStore looks first.
ss_install_demo() {
  local container=$1
  rm -rf "$container/tmp/StarhopDemo"
  mkdir -p "$container/tmp/StarhopDemo/covers"
  cp "$ss_demo/Starhop Demo.segue.json" "$container/tmp/StarhopDemo/"
  cp "$ss_demo/covers/"*.png "$container/tmp/StarhopDemo/covers/"
}
