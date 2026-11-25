#!/bin/zsh
# Launch the Debug Mac app on a scratch library and check it stays up. Run it before every release:
# build 245's Mac build crashed at launch (a menu read an object its environment didn't have), and nothing
# else launches the Mac app on the way to TestFlight (docs/lessons.md).
#
#   Tools/release/smoke-mac.sh            build, launch for 12 seconds, quit
#   Tools/release/smoke-mac.sh --no-build launch what's already built
#
# Builds into build/DerivedData-smoke, so it never fights another build over build/DerivedData. Stops only
# the process it started. Exit 0 when the app stayed up with no fatal error; 1 otherwise, with the log's
# last lines.
set -u
root=${0:A:h:h:h}
cd "$root" || exit 1
derived="$root/build/DerivedData-smoke"
log="$root/build/smoke-mac.log"
app="$derived/Build/Products/Debug/Starhop.app/Contents/MacOS/Starhop"

if [[ ${1:-} != --no-build ]]; then
  xcodegen generate --quiet >/dev/null || exit 1
  if ! xcodebuild -project Starhop.xcodeproj -scheme Starhop -destination 'platform=macOS' \
      -derivedDataPath "$derived" CODE_SIGN_IDENTITY=- build -quiet >"$root/build/smoke-mac-build.log" 2>&1; then
    echo "smoke-mac: the Mac build failed (build/smoke-mac-build.log)"
    grep -E "error:" "$root/build/smoke-mac-build.log" | head -5
    exit 1
  fi
fi
[[ -x $app ]] || { echo "smoke-mac: no app at $app"; exit 1; }

# One launch at a time across every worktree: two Debug apps share one sandbox container and its scratch
# library, and on 2026-11-24 two smokes at once (the lead's gate and the art director's) failed one of them.
# The lock is a directory in the main checkout, as run.sh's shots lock is; a dead holder's lock is taken over.
lock=/Users/nichris/Desktop/Starhop/build/mac-launch.lock
mkdir -p "${lock:h}"
waited=0
until mkdir "$lock" 2>/dev/null; do
  holder_pid=$(cat "$lock/pid" 2>/dev/null)
  if [[ -n $holder_pid ]] && ! kill -0 "$holder_pid" 2>/dev/null; then rm -rf "$lock"; continue; fi
  (( waited == 0 )) && echo "smoke-mac: waiting for $lock (held by pid ${holder_pid:-?})"
  sleep 2; waited=$((waited + 2))
  (( waited >= 300 )) && { echo "smoke-mac: gave up after 5 minutes waiting for $lock"; exit 1; }
done
echo $$ > "$lock/pid"
pid=""
trap '[[ -n $pid ]] && kill $pid 2>/dev/null; rm -rf "$lock"' EXIT

# The build is ad hoc (CODE_SIGN_IDENTITY=-), so project.yml leaves out the iCloud entitlements, which need
# a provisioning profile, and the app can't start sync; -StarhopSyncOff says so anyway, so a smoke run
# never reaches iCloud however it was signed (docs/plans/sync.md).
"$app" -StarhopScratch YES -StarhopSyncOff YES -StarhopMapMode network >"$log" 2>&1 &
pid=$!
sleep 12
if kill -0 $pid 2>/dev/null && ! grep -q "Fatal error" "$log"; then
  kill $pid 2>/dev/null
  wait $pid 2>/dev/null
  pid=""
  echo "smoke-mac: the Mac app launched and stayed up for 12 seconds"
  exit 0
fi
kill $pid 2>/dev/null
pid=""
echo "smoke-mac: the Mac app didn't stay up. The log's last lines:"
tail -5 "$log"
exit 1
