#!/usr/bin/env bash
# Packs the PC render kit (docs/marketing/store/video.md, the PC render): build/video/starhop-sky-pc.zip, holding
# sky.py, flight.json, "Render Starhop sky.bat", render.ps1 and README.txt in a folder called starhop-sky.
# When the frames come back: unzip them to build/video/sky-pc, then SKY=build/video/sky-pc COMP_ONLY=1 Tools/video/build.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../../.."
/usr/bin/python3 Tools/video/flight.py
kit=build/video/pc-kit/starhop-sky
rm -rf "${kit:?}"
mkdir -p "$kit"
cp Tools/video/blender/sky.py build/video/flight.json "$kit/"
# Windows text: CRLF line ends.
for f in "Render Starhop sky.bat" render.ps1 README.txt; do
  perl -pe 's/\r?\n/\r\n/' "Tools/video/pc/$f" > "$kit/$f"
done
rm -f build/video/starhop-sky-pc.zip
(cd build/video/pc-kit && zip -qrX ../starhop-sky-pc.zip starhop-sky)
ls -la build/video/starhop-sky-pc.zip
