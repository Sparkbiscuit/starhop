#!/usr/bin/env bash
# Builds Starhop Display's cuts into Tools/promo/face/fonts/ (OTF and WOFF2). The first run makes a venv under
# build/ with fontTools, skia-pathops and brotli.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
py="$root/build/fontenv/bin/python"
if [[ ! -x $py ]]; then
  python3 -m venv "$root/build/fontenv"
  "$root/build/fontenv/bin/pip" install -q fonttools skia-pathops brotli
fi
"$py" "$here/build.py" "$@"
