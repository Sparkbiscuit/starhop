#!/usr/bin/env bash
# The verification gate: proves the HEAD of the checkout it runs in is fit for TestFlight.
#
#   Tools/verify.sh            the gate: every stage, with the UI smoke on starhop-phone and starhop-ipad
#   Tools/verify.sh --quick    everything but the UI smoke (for checking work in progress); writes no record
#   Tools/verify.sh --full     the same, with the whole UI suites in place of the smoke (Tools/uitests/batches.sh)
#
# Stages, in this order, stopping at the first failure:
#   xcodegen            regenerate the project (it's untracked and goes stale)
#   pkg-core, pkg-store, pkg-sources, pkg-analysis    swift test in each package (792, 294, 118 and 45 tests)
#   ios-build           the iOS app, Debug, for the simulator
#   smoke-mac           Tools/release/smoke-mac.sh: build the Mac app, launch it, check it stays up
#   strings             Tools/strings/check.py: the copy rules
#   ui-phone, ui-ipad   the UI smoke (Tools/uitests/smoke.txt) through Tools/uitests/run.sh; --full: batches.sh
# Each runs under Tools/time-limit.sh. A package test that fails is run once more, one test at a time, and says so
# (the timing tests miss when the Mac is loaded); every other stage runs once.
#
# On a pass of the default or --full mode, it writes a record for the commit, only if the tree was clean
# at the start and at the end and HEAD never moved: <git common dir>/starhop-verify/<full sha>.ok, which
# every worktree sees. Tools/release/upload-testflight.sh refuses a commit without one.
# The log is build/verify/<full sha>-<mode>.log, and each stage's own output is in build/verify/<sha>-<mode>/.
# It ends with a one-screen summary. Exit 0 only if every stage passed.
#
# The UI stages wait for the shots lock (build/shots.lock in the main checkout, shared by every worktree),
# so a wait while another agent holds a simulator is normal.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 1
source "$root/Tools/release/common.sh"   # tree_state, and its set -e that the line below undoes
set +e
source "$root/Tools/release/verify-gate.sh"
tl="$root/Tools/time-limit.sh"

mode=default
case "${1:-}" in
  "") ;;
  --quick) mode=quick ;;
  --full) mode=full ;;
  *) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
[[ $# -le 1 ]] || { echo "verify.sh: one option at most" >&2; exit 2; }

sha="$(git rev-parse HEAD)"
start_tree="$(tree_state)"
logdir="$root/build/verify"
log="$logdir/$sha-$mode.log"
stagedir="$logdir/$sha-$mode"
rm -rf "$stagedir"; mkdir -p "$stagedir"
: > "$log"
stages_file="$stagedir/stages.txt"; : > "$stages_file"
xcode="$(xcodebuild -version 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')"

say_both() { printf '%s\n' "$*" | tee -a "$log"; }
say_both "verify ($mode) of $sha in $root, $(date '+%F %H:%M:%S'), $xcode"
if [[ $mode != quick && -n "$start_tree" ]]; then
  say_both "note: the tree has uncommitted changes, so this run can pass but will write no record"
fi

results=()      # "name|pass|42s|note" or "name|FAIL|42s|"
failed_stage=""
stage_n=0
# stage <name> <time limit in seconds> <command...>; returns 0 on a pass. A package stage that fails runs once more.
stage() {
  local name=$1 secs=$2 attempts=1 try rc t0 dur note="" out
  shift 2
  [[ $name == pkg-* ]] && attempts=2
  stage_n=$((stage_n + 1))
  out="$stagedir/$(printf '%02d' $stage_n)-$name.log"
  : > "$out"
  say_both "$(date +%H:%M:%S) $name ..."
  t0=$SECONDS
  for try in $(seq 1 $attempts); do
    { printf '### %s (try %d, limit %ss): %s\n' "$name" "$try" "$secs" "$*"; } >> "$out"
    if (( try > 1 )); then   # the second try runs the tests one at a time: the timing tests miss when 792 tests share a loaded Mac
      "$tl" "$secs" "$@" --no-parallel >> "$out" 2>&1
    else
      "$tl" "$secs" "$@" >> "$out" 2>&1
    fi
    rc=$?
    (( rc == 0 )) && break
    if (( try < attempts )); then
      note="passed on a second, serial try"
      printf '### %s failed (exit %d); running it once more, serially\n' "$name" "$rc" >> "$out"
      say_both "         $name failed (exit $rc); running it once more"
    fi
  done
  dur=$((SECONDS - t0))
  { cat "$out"; echo; } >> "$log"
  if (( rc == 0 )); then
    results+=("$name|pass|${dur}s|$note")
    printf 'stage %s pass %ss%s\n' "$name" "$dur" "${note:+ ($note)}" >> "$stages_file"
    say_both "         $name passed in ${dur}s"
    return 0
  fi
  results+=("$name|FAIL|${dur}s|")
  failed_stage="$name"; failed_out="$out"; failed_rc=$rc
  say_both "         $name FAILED (exit $rc) after ${dur}s"
  return 1
}

# ui_args: the -only-testing arguments for Tools/uitests/smoke.txt, one per line.
ui_args() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' Tools/uitests/smoke.txt | awk 'NF{print "-only-testing:StarhopUITests/" $1}'; }

# The package tests take turns across every worktree: their timing tests miss when two or three gates
# run 1,300 tests each at once (2026-11-24: load 150 to 250, four budgets missed in one run). A directory
# lock in the main checkout, as the shots lock is; a dead holder's lock is taken over; 30 minutes at most.
pkg_lock=/Users/nichris/Desktop/Starhop/build/pkg-tests.lock
pkg_lock_held=0
pkg_lock_take() {
  local waited=0 holder
  mkdir -p "$(dirname "$pkg_lock")"
  until mkdir "$pkg_lock" 2>/dev/null; do
    holder=$(cat "$pkg_lock/pid" 2>/dev/null || true)
    if [[ -n $holder ]] && ! kill -0 "$holder" 2>/dev/null; then rm -rf "$pkg_lock"; continue; fi
    (( waited == 0 )) && say_both "         waiting for the package tests lock (held by pid ${holder:-?})"
    sleep 5; waited=$((waited + 5))
    if (( waited >= 1800 )); then say_both "         gave up after 30 minutes waiting for $pkg_lock"; return 1; fi
  done
  echo $$ > "$pkg_lock/pid"; pkg_lock_held=1
}
pkg_lock_free() { (( pkg_lock_held )) && rm -rf "$pkg_lock"; pkg_lock_held=0; return 0; }
trap pkg_lock_free EXIT

run_all() {
  stage xcodegen 120 xcodegen generate --spec project.yml --quiet || return 1
  local p
  pkg_lock_take || return 1
  for p in Core Store Sources Analysis; do
    stage "pkg-$(echo "$p" | tr 'A-Z' 'a-z')" 1500 swift test --package-path "Packages/Starhop$p" || { pkg_lock_free; return 1; }
  done
  pkg_lock_free
  stage ios-build 1800 xcodebuild build -project Starhop.xcodeproj -scheme Starhop -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$root/build/DerivedData" \
    COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO -quiet || return 1
  stage smoke-mac 1200 Tools/release/smoke-mac.sh || return 1
  stage strings 120 python3 -I Tools/strings/check.py || return 1
  # Every UI test class needs a time estimate in batches.sh, or --full refuses to start (2026-11-25: four
  # new classes stopped a full run at 03:09). Checked here so a quick run catches it.
  stage ui-table 60 Tools/uitests/batches.sh --plan phone || return 1
  [[ $mode == quick ]] && return 0
  local args=()
  if [[ $mode == default ]]; then
    while IFS= read -r a; do args+=("$a"); done < <(ui_args)
    # run.sh builds the UI tests once, on the phone; the iPad run reuses that build.
    stage ui-phone 3600 Tools/uitests/run.sh phone "${args[@]}" || return 1
    stage ui-ipad 3600 Tools/uitests/run.sh --no-build ipad "${args[@]}" || return 1
  else
    stage ui-phone 10800 Tools/uitests/batches.sh phone || return 1
    stage ui-ipad 14400 Tools/uitests/batches.sh --no-build ipad || return 1
  fi
}

total_t0=$SECONDS
run_all
status=$?
total=$((SECONDS - total_t0))

# The record: a pass of the default or --full mode, on a commit that stayed clean and never moved.
record=""
if (( status == 0 )) && [[ $mode != quick ]]; then
  end_sha="$(git rev-parse HEAD)"; end_tree="$(tree_state)"
  if [[ -n "$start_tree" || -n "$end_tree" ]]; then
    record="no record: the tree had uncommitted changes ($([[ -n $start_tree ]] && echo 'at the start' || echo 'by the end'))"
  elif [[ "$end_sha" != "$sha" ]]; then
    record="no record: HEAD moved from ${sha:0:10} to ${end_sha:0:10} during the run"
  elif gate_write_record "$sha" "$mode" "$xcode" "$stages_file"; then
    record="record written: $(gate_record_path "$sha")"
  else
    record="no record: couldn't write $(gate_record_path "$sha")"; status=1
  fi
elif (( status == 0 )); then
  record="quick run: no record (uploads need a default or --full run)"
fi

{
  echo
  echo "================ verify ($mode) ${sha:0:10}: $([[ $status == 0 ]] && echo PASS || echo FAIL), ${total}s ================"
  for r in ${results[@]+"${results[@]}"}; do
    IFS='|' read -r n v d x <<< "$r"
    printf '  %-13s %-4s %7s  %s\n' "$n" "$v" "$d" "$x"
  done
  if [[ -n "$failed_stage" ]]; then
    echo
    echo "first errors in $failed_stage (exit $failed_rc; full output: $failed_out):"
    errs="$(grep -aE 'error:|✘|Fatal error|FAILED|failed|Expectation failed|could not|No such' "$failed_out" | grep -av '^###' | grep -avE 'started\.$|passed after' | head -12 | cut -c1-220)"
    [[ -n "$errs" ]] || errs="$(tail -12 "$failed_out" | cut -c1-220)"
    printf '%s\n' "$errs" | sed 's/^/  /'
  fi
  [[ -z "$record" ]] || { echo; echo "$record"; }
  echo "log: $log"
} | tee -a "$log"
exit $status
