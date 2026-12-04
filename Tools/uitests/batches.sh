#!/bin/bash
# Runs every StarhopUITests class on one simulator, in batches that each fit run.sh's 14 minutes (one
# run.sh call is capped there; the whole suite takes several times that). Tools/verify.sh --full uses it.
#
#   Tools/uitests/batches.sh [--no-build] [--plan] phone|ipad
#
#   --no-build   don't build first (the first batch builds by default; the rest reuse that build)
#   --plan       print the batches and stop
#
# Batches are packed from the estimate table below (seconds on starhop-phone; iPad takes about twice as
# long, with its own numbers where it differs). A class that is in UITests/ but not in the table stops the
# run before anything starts, so a new class can't be left out of --full without somebody noticing. Every
# batch runs even after one fails, so one run shows every failure; the exit code is 1 if any batch failed
# or ran no tests. Each batch's log: build/uitests/batches/<device>-<n>.log; its result bundle is in
# build/uitests/ as run.sh leaves it.
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cd "$root" || exit 1

CAP=540     # estimated seconds per batch; the real cap is 840 (run.sh's 14 minutes), so the estimates may be 55% low

# class                  phone  ipad      (estimated seconds)
TABLE='
AccessibilityEvidenceTests 400   600
AccessibilityWalkTests     300   500
AuditTests                 100   200
BoothLiveActivityTests     165    10
BoothTests                 130   200
DynamicTypeTests           100   120
EditingTests               290   420
EverySongTests              30    60
FeatureAuditTests           335   460
FileImportTests            170   250
FileStatesTests             60   120
FunnelTests                420   600
GateShotVariants           155   200
GateShots                  210   400
GateShotsFinal             260   300
GhostCardTests              25    50
HitTargetTests              60   120
JotAccessibilitySizeTests  115   250
JotAnywhereTests           280   420
KeyboardTests               10   300
LargerTextMapTests         140    60
LibraryProgressTests        30    60
ListenTests                165   330
MapFocusTests                60    60
MapInspectorTests             5    60
MixCheckUITests            170   260
OnboardingTests            360   440
PlansScreenTests           240   300
PairCardTests               45    90
PlaybackTests              100   200
ReviewShotsTests            40     5
ProGateTests               120   240
SampleSkyTests             210   400
SetEditRowTests              60    30
ShareCardTests               45    90
ShareLinkTests               50   100
ShowOnMapTests             345   300
SidebarTests                60   200
SmokeTests                  90   180
SprintTests                100   200
StarhopLinkTests             5     5
VoiceControlTests          120   240
VoiceOverTests              40    80
WeekCardTests               40    80
WheelCodesGateTests        450    10
WholeFileTests              25    50
'
SKIP='StarhopUITestCase'     # the base class: it has no tests of its own

build=1; plan=0
while [[ ${1:-} == --* ]]; do
  case $1 in
    --no-build) build=0 ;;
    --plan) plan=1 ;;
    *) sed -n '2,15p' "$0"; exit 2 ;;
  esac
  shift
done
case ${1:-} in
  phone) col=2 ;;
  ipad) col=3 ;;
  *) sed -n '2,15p' "$0"; exit 2 ;;
esac
device=$1

# Every class in UITests/ is in the table (or skipped), and every table row is a class there.
found=$(grep -hE '^(final )?class [A-Za-z0-9_]+' UITests/*.swift | sed -E 's/^(final )?class ([A-Za-z0-9_]+).*/\2/' | sort -u)
listed=$(printf '%s\n' "$TABLE" | awk 'NF{print $1}' | sort -u)
missing=$(comm -23 <(printf '%s\n' "$found" | grep -vxF "$SKIP") <(printf '%s\n' "$listed"))
gone=$(comm -13 <(printf '%s\n' "$found") <(printf '%s\n' "$listed"))
if [[ -n $missing || -n $gone ]]; then
  [[ -n $missing ]] && echo "batches.sh: in UITests/ but not in the table: $(echo $missing). Add each with an estimate." >&2
  [[ -n $gone ]] && echo "batches.sh: in the table but not in UITests/: $(echo $gone). Remove it." >&2
  exit 2
fi

# First-fit packing, biggest classes first: one line per batch, "estimate: Class Class ...".
batches=$(printf '%s\n' "$TABLE" | awk -v c=$col 'NF{print $1, $c}' | sort -k2 -nr | awk -v cap=$CAP '
  { placed = 0
    for (i = 1; i <= n; i++) if (load[i] + $2 <= cap) { load[i] += $2; list[i] = list[i] " " $1; placed = 1; break }
    if (!placed) { n++; load[n] = $2; list[n] = " " $1 } }
  END { for (i = 1; i <= n; i++) print load[i] ":" list[i] }')

if (( plan )); then
  printf '%s\n' "$batches" | awk '{ sub(":", "", $1); printf "batch %d (about %s s):", NR, $1; for (i = 2; i <= NF; i++) printf " %s", $i; print "" }'
  exit 0
fi

mkdir -p build/uitests/batches
failed=0; n=0; summary=""
while IFS= read -r line; do
  [[ -n $line ]] || continue
  n=$((n + 1))
  classes=${line#*:}
  args=(); for c in $classes; do args+=("-only-testing:StarhopUITests/$c"); done
  flags=(); (( build == 0 || n > 1 )) && flags+=(--no-build)
  log="build/uitests/batches/$device-$n.log"
  t0=$SECONDS
  echo "$(date +%H:%M:%S) batch $n:$classes"
  Tools/uitests/run.sh ${flags[@]+"${flags[@]}"} "$device" "${args[@]}" > "$log" 2>&1
  code=$?
  p=$(grep -c "' passed" "$log"); f=$(grep -c "' failed" "$log")
  verdict=ok
  if (( code != 0 || f > 0 || p == 0 )); then verdict=FAILED; failed=1; fi
  line="batch $n [$(echo $classes)]: $verdict, exit $code, $p passed, $f failed, $((SECONDS - t0))s ($log)"
  echo "$line"
  summary="$summary$line"$'\n'
  if [[ $verdict == FAILED ]]; then grep -E "error:|' failed" "$log" | head -8 | sed 's/^/    /'; fi
done <<< "$batches"
echo "--- $device, all UI classes ---"
printf '%s' "$summary"
exit $failed
