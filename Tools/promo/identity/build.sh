#!/usr/bin/env bash
# The wordmark sheets: Tools/promo/identity/build.sh [round] [outdir]
#   1   wordmarks.swift  -> docs/design/wordmark/round1 (four directions)
#   2   round2.swift     -> docs/design/wordmark/round2 (A made Starhop's own)
#   3   round3.swift     -> docs/design/wordmark/round3 (A5, the shooting star; the default)
#   4   round4.swift     -> docs/design/wordmark/round4 (Midflight: the star off the r's arm, held still)
#   4b  round4b.swift    -> docs/design/wordmark/round4/frames (the sign-off's flight held at seven instants)
#   5   round5.swift     -> docs/design/wordmark/round5/comet (the comet on the arm's own arc; its star and trail three ways)
#   5b  round5b.swift    -> docs/design/wordmark/round5/mark (one stroke: the arm thins and turns gold into the stardust trail; comet.swift draws it)
#   assets  only One hop's renders and letters.py's outlines (build/identity), for the storyboards' end cards
#   Rounds 2 and 3 take their letters from letters.py, run in the face's venv (Tools/promo/face/build.sh makes it).
# Needs the One hop render (ictool, below) and the storyboards' galaxy and badge (Tools/promo/storyboard/frames.py, previz.py).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
cd "$root"
round=${1:-3}
mkdir -p build/identity
ictool="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
icon() { "$ictool" "$1" --export-image --output-file "$2" --platform iOS --rendition Default --width 1024 --height 1024 --scale 1 >/dev/null; }
[[ -f build/identity/icon-1024.png ]] || icon App/Resources/AppIcon.icon build/identity/icon-1024.png
if [[ $round == 1 ]]; then
  swiftc -O -o build/identity/wordmarks "$here/wordmarks.swift"
  build/identity/wordmarks "${2:-docs/design/wordmark/round1}"
  exit
fi
# One hop without its gold and its light, for the sign-off's first stills: the hop's path shows dark in the sand.
if [[ ! -f build/identity/icon-nohop-1024.png ]]; then
  rm -rf build/identity/nohop.icon && cp -R App/Resources/AppIcon.icon build/identity/nohop.icon
  python3 -I -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p))
d["groups"] = [g for g in d["groups"] if not any(l["name"] in ("Light", "Hop") for l in g["layers"])]
json.dump(d, open(p, "w"), indent=2)' build/identity/nohop.icon/icon.json
  icon build/identity/nohop.icon build/identity/icon-nohop-1024.png
fi
[[ -x build/fontenv/bin/python ]] || { echo "Run Tools/promo/face/build.sh first (it makes build/fontenv)"; exit 1; }
build/fontenv/bin/python -I "$here/letters.py"
[[ $round == assets ]] && exit
if [[ $round == 5b ]]; then
  # Round 5b's mark is drawn by comet.swift, which the film shares; with two files the sheet's must be main.swift.
  mkdir -p build/identity/round5b.src && cp "$here/round5b.swift" build/identity/round5b.src/main.swift
  swiftc -O -o build/identity/round5b build/identity/round5b.src/main.swift "$here/comet.swift"
else
  swiftc -O -o "build/identity/round$round" "$here/round$round.swift"
fi
"build/identity/round$round" "${2:-docs/design/wordmark/round${round%b}}"
