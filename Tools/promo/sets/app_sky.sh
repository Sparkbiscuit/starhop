#!/usr/bin/env bash
# A famous set's sky in the app's own look (docs/marketing/playbook/skies.md, How one is made, step 4): the set's crate
# drawn by the app's own Star Map renderer (the Debug build's sky export, App/Debug/SkyBanner.swift) with the famous
# night lit as a route, at the iPad's proportions, 2160x2700. Nothing painted, no Blender: Nick, 2026-12-03 (voice.md).
#
#   CHECKOUT=<checkout with an iOS Debug build> Tools/promo/sets/app_sky.sh <set folder> <out.png> [scale] [fit]
#
# <set folder> is make_set.py's (its "Starhop Demo.segue.json" and route.txt). It loads that crate as the demo library
# on the phone simulator through Tools/promo/review/gate-shots.sh (the shared shots lock, one simulator), lights
# route.txt, and writes the untitled sky to <out.png>. Then Tools/promo/sets/title.swift puts the title on.
#
# scale (default 3) is pixels per point: how big the app draws its stars, lines and labels against the picture. 3 is
# the iPad's look. At 5, the phone's, the lines go fat and the lit route's labels pile up (what read as cartoony on
# Dec 2); on SHM Ultra 2013, 3.5 and 4 already collided. Go lower for a bigger crate, never higher.
# fit (default 0.05,0.15,0.95,0.96) is the rectangle, as fractions of the picture, the chart's stars fill; the top 15%
# is left for the title. Move it to leave the title its room somewhere else.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
set_dir=${1:?set folder}; out=${2:?out.png}
scale=${3:-3}; fit=${4:-0.05,0.15,0.95,0.96}
[[ -f $set_dir/route.txt ]] || { echo "no route.txt in $set_dir (make_set.py writes it once every stop checks out)" >&2; exit 2; }
json="$set_dir/Starhop Demo.segue.json"
[[ -f $json ]] || { echo "no Starhop Demo.segue.json in $set_dir" >&2; exit 2; }

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
# gate-shots evals the line's arguments, so a title's \ " $ and ` are escaped inside the double quotes.
route=$(sed -e 's/[\\"$`]/\\&/g' "$set_dir/route.txt")
echo "phone|sky|WAIT=25 FILE=set-sky.png -StarhopSkyBanner set-sky.png -StarhopSkyBannerSize 2160x2700 -StarhopSkyBannerScale $scale -StarhopSkyBannerInsets 0.14,0.05,0.04,0.05 -StarhopSkyBannerFit $fit -StarhopSkyBannerView links -StarhopSkyBannerRoute \"$route\"" > "$work/routes.txt"
DEMO_JSON="$json" "$root/Tools/promo/review/gate-shots.sh" "$work/routes.txt" "$work"
cp "$work/phone-sky.png" "$out"
echo "$out"
