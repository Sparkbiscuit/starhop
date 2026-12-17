#!/usr/bin/env bash
# Runs the StarhopUITests (UITests/README.md) on starhop-phone or starhop-ipad (or starhop-ipad13, iPadOS 27.2).
#
#   Tools/uitests/run.sh [--no-build] phone|ipad|ipad13|phone27 [-only-testing:StarhopUITests/Class[/test] ...]
#
# It builds the tests for the iOS Simulator (unless --no-build), then takes the shots lock that
# Tools/shots/shoot.sh uses (build/shots.lock in the main checkout; it waits up to 20 minutes), boots the
# simulator by UDID, holds it with a process naming its UDID (Lagoon Air's foreman shuts down any simulator
# nothing names), runs the tests, then shuts down what it booted and frees the lock. A run gives up after
# 14 minutes so the lock is never held for 15. Extra arguments go to xcodebuild (-only-testing, ...).
#
# The tests read Nick's library, "DJ notes.enriched.segue.json", from this checkout or the main one
# (SEED=path overrides), and pass its path to the app. The result bundle and log land in build/uitests/.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
main=/Users/nichris/Desktop/Starhop
lock="$main/build/shots.lock"
derived="$root/build/DerivedData"
out="$root/build/uitests"

# A time limit that stops the command and everything it started; perl alarm stopped only xcodebuild
# and could leave its compilers running (docs/lessons.md, 2026-11-18).
tmo() { /Users/nichris/Desktop/Starhop/Tools/time-limit.sh "$@"; }
log() { printf '%s\n' "$*" >&2; }

build=1
if [[ ${1:-} == --no-build ]]; then build=0; shift; fi
case ${1:-} in
  phone) udid=16978616-FE5B-4E2B-86A1-6424881BDB02 ;;
  ipad) udid=8A72D81A-4960-4AC0-928A-0FC4659641D7 ;;
  # The store's 13" iPad, on iPadOS 27.2 (starhop-ipad is 26.5): for what changed between them, like the roots'
  # Show Sidebar (SidebarTests).
  ipad13) udid=ECDB0035-11EE-4993-B848-8DCDF8426C0F ;;
  # starhop-shots, an iPhone 17 Pro on iOS 27.2 (starhop-phone is 26.5): where XCUITest can run VoiceOver
  # itself (AccessibilityWalkTests).
  phone27) udid=33830452-61E8-4729-A6A1-62A1270442B8 ;;
  *) sed -n '2,14p' "$0"; exit 2 ;;
esac
device=$1
shift

seed=${SEED:-}
if [[ -z $seed ]]; then
  for candidate in "$root/DJ notes.enriched.segue.json" "$main/DJ notes.enriched.segue.json"; do
    [[ -f $candidate ]] && { seed=$candidate; break; }
  done
fi
[[ -n $seed ]] || { log "no seed library (set SEED=path)"; exit 2; }

mkdir -p "$out"
if (( build )); then
  # The project is generated and untracked: a checkout's copy goes stale when a merge adds files (on
  # 2026-11-18 the main checkout's was from the morning and the widgets failed to compile).
  (cd "$root" && xcodegen generate --spec project.yml --quiet) || { log "xcodegen failed"; exit 1; }
  log "building the UI tests"
  tmo 1500 xcodebuild build-for-testing -project "$root/Starhop.xcodeproj" -scheme StarhopUITests \
    -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath "$derived" \
    COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO > "$out/build.log" 2>&1 \
    || { log "build failed: $out/build.log"; exit 1; }
fi

# --- Lock, and cleanup on the way out -----------------------------------------------------------------
mkdir -p "$main/build"
waited=0
until mkdir "$lock" 2>/dev/null; do
  # A holder that died without freeing the lock (stopped from outside) leaves it behind: take it over
  # rather than wait 20 minutes for nobody (2026-11-17: three runs gave up behind a dead pid).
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
holder=""
booted=0
cleanup() {
  [[ ${CONTRAST:-} == 1 ]] && tmo 60 xcrun simctl ui "$udid" increase_contrast disabled >/dev/null 2>&1 || true
  if (( booted )); then
    tmo 60 xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    log "shut down $udid"
  fi
  [[ -n $holder ]] && kill "$holder" 2>/dev/null || true
  rm -rf "$lock"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# --- Simulator ------------------------------------------------------------------------------------------
perl -e 'sleep 3600' "$udid" &
holder=$!
if ! xcrun simctl list devices booted | grep -q "$udid"; then
  t=0
  while (( $(xcrun simctl list devices booted | grep -c '(Booted)') >= 4 )); do
    (( t == 0 )) && log "four simulators are booted machine-wide; waiting"
    sleep 15; t=$((t + 15))
    (( t >= 300 )) && { log "still four booted after 5 minutes"; exit 1; }
  done
  tmo 120 xcrun simctl boot "$udid"
  booted=1
fi
tmo 300 xcrun simctl bootstatus "$udid" -b >/dev/null
# CONTRAST=1 runs the tests under Increase Contrast (switched off again on the way out).
[[ ${CONTRAST:-} == 1 ]] && tmo 60 xcrun simctl ui "$udid" increase_contrast enabled >/dev/null 2>&1 || true
# A fresh runner each time: right after a build, xcodebuild sometimes ran the runner already installed.
tmo 60 xcrun simctl uninstall "$udid" com.christoforakis.starhop.uitests.xctrunner >/dev/null 2>&1 || true
# And a fresh app, which ends any Live Activity an earlier run or shot left up. While Booth's activity is up,
# the system launches Starhop in the background, with none of the test's flags, to hand it the activity's
# events; one of those launches landed between XCTest's install and its launch, XCTest brought that process
# forward instead of starting its own, and the first test met the earlier run's library with no reset
# (2026-11-29: AuditTests.testFirstLaunch, after a night left open on the phone).
tmo 60 xcrun simctl terminate "$udid" com.christoforakis.starhop >/dev/null 2>&1 || true
tmo 60 xcrun simctl uninstall "$udid" com.christoforakis.starhop >/dev/null 2>&1 || true

# --- Tests ----------------------------------------------------------------------------------------------
stamp=$(date +%Y%m%d-%H%M%S)
bundle="$out/$device-$stamp.xcresult"
status=0
TEST_RUNNER_STARHOP_SEED="$seed" tmo 840 xcodebuild test-without-building -project "$root/Starhop.xcodeproj" \
  -scheme StarhopUITests -destination "id=$udid" -derivedDataPath "$derived" \
  -resultBundlePath "$bundle" COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO "$@" \
  > "$out/$device-$stamp.log" 2>&1 || status=$?
grep -E "Test (Case|Suite).*(passed|failed|skipped)|error:|Executed" "$out/$device-$stamp.log" | tail -80 || true
log "log: $out/$device-$stamp.log"
log "results: $bundle"
exit $status
