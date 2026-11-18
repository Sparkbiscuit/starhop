#!/usr/bin/env bash
# Pulls the screenshots a UI test run attached (GateShots, UITests/GateShots.swift) out of its result bundle
# as PNGs, one file per attachment, named for the attachment: phone-set-page.png, ipad-set-page.png, ...
#
#   Tools/uitests/extract-shots.sh <xcresult> <outdir> [--all]
#
# <xcresult> is a bundle Tools/uitests/run.sh wrote (build/uitests/<device>-<stamp>.xcresult). <outdir> is
# made if it isn't there, and files already in it with the same names are replaced. By default only the
# attachments named phone-*, ipad-* or mac-* come out (the gate shots); --all takes every attachment that is
# a PNG, such as the Show on Map tests' "the map after ..." shots, named for their test attachments.
#
# It uses `xcrun xcresulttool export attachments`, which writes each attachment under a UUID with a
# manifest.json naming them; the manifest is how the files get their names back.
set -euo pipefail

tmo() { /Users/nichris/Desktop/Starhop/Tools/time-limit.sh "$@"; }
log() { printf '%s\n' "$*" >&2; }

all=0
args=()
for arg in "$@"; do
  if [[ $arg == --all ]]; then all=1; else args+=("$arg"); fi
done
if (( ${#args[@]} != 2 )); then sed -n '2,13p' "$0"; exit 2; fi
bundle=${args[0]}
outdir=${args[1]}
[[ -d $bundle ]] || { log "no result bundle at $bundle"; exit 2; }

scratch=$(mktemp -d "${TMPDIR:-/tmp}/starhop-shots.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$outdir"

tmo 300 xcrun xcresulttool export attachments --path "$bundle" --output-path "$scratch" >/dev/null 2>"$scratch/export.err" \
  || { log "export failed:"; cat "$scratch/export.err" >&2; exit 1; }
[[ -f $scratch/manifest.json ]] || { log "the export wrote no manifest"; exit 1; }

# The manifest lists every test's attachments: exportedFileName (a UUID) and suggestedHumanReadableName,
# which is "<name>_<n>_<UUID>.<ext>". Copies each PNG to <outdir>/<name>.png.
python3 -I - "$scratch" "$outdir" "$all" <<'PY'
import json, os, re, shutil, sys

scratch, outdir, take_all = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
manifest = json.load(open(os.path.join(scratch, "manifest.json")))
gate = re.compile(r"^(phone|ipad|mac)-")
copied, seen = [], {}
for test in manifest:
    for attachment in test.get("attachments", []):
        exported = attachment["exportedFileName"]
        if not exported.lower().endswith(".png"):
            continue
        human = attachment.get("suggestedHumanReadableName", exported)
        name = re.sub(r"_\d+_[0-9A-Fa-f-]{36}\.[A-Za-z0-9]+$", "", human)
        name = re.sub(r"\.png$", "", name)
        if not take_all and not gate.match(name):
            continue
        safe = re.sub(r"[^A-Za-z0-9._ -]", "-", name).strip()
        # A name used twice (a test run again, or twice in one test) keeps the latest, the state the test
        # ended on.
        stamp = attachment.get("timestamp", 0)
        if safe not in seen or stamp >= seen[safe][0]:
            seen[safe] = (stamp, exported)
for safe, (_, exported) in sorted(seen.items()):
    target = os.path.join(outdir, safe + ".png")
    shutil.copyfile(os.path.join(scratch, exported), target)
    copied.append(target)
for target in copied:
    print(target)
print(f"{len(copied)} shots in {outdir}", file=sys.stderr)
PY
