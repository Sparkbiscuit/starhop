#!/usr/bin/env bash
# Builds Starhop Display's cuts into Tools/promo/face/fonts/ (OTF and WOFF2). The first run makes a venv under
# build/ with fontTools, skia-pathops and brotli.
#   build.sh [style ...]        round 3's cuts (Flare, Wedge, Cut)
#   build.sh --r4 [spec ...]    round 4's directions (orbit, vega, atlas) into fonts/r4/
#   build.sh --r5 [spec ...]    round 5's refinements of Vega into fonts/r5/
#   build.sh --r6 [spec ...]    round 6's face, in its settings, into fonts/r6/
#   build.sh --full             the finished face (round 6's F2, its whole set) into fonts/Starhop-Semibold.otf
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
py="$root/build/fontenv/bin/python"
if [[ ! -x $py ]]; then
  python3 -m venv "$root/build/fontenv"
  "$root/build/fontenv/bin/pip" install -q fonttools skia-pathops brotli
fi
if [[ ${1:-} == --r4 ]]; then
  shift
  "$py" "$here/build4.py" "$@"
elif [[ ${1:-} == --r5 || ${1:-} == --r6 ]]; then
  "$py" "$here/build4.py" "$@"
elif [[ ${1:-} == --full ]]; then
  "$py" "$here/full.py"
else
  "$py" "$here/build.py" "$@"
fi
