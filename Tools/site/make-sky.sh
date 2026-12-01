#!/usr/bin/env bash
# The hero's sky (Tools/site/sky.swift, docs/design/site-sky.md): renders it at full size and writes the page's
# files into site/img: sky-{wide,narrow}.webp at full size, @1x.webp at half, and .png at half (the fallback).
#   Tools/site/make-sky.sh
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root"
work=build/site/sky-full
mkdir -p "$work"
swiftc -O -o build/site/sky Tools/site/sky.swift
build/site/sky "$work"
for name in sky-wide sky-narrow; do
  full="$work/$name.png"
  w=$(sips -g pixelWidth "$full" | awk '/pixelWidth/ {print $2}')
  half="$work/$name-half.png"
  sips -s format png --resampleWidth $((w / 2)) "$full" --out "$half" >/dev/null
  cwebp -quiet -q 92 -m 6 -sharp_yuv -sns 0 -f 0 "$full" -o "site/img/$name.webp"
  cwebp -quiet -q 92 -m 6 -sharp_yuv -sns 0 -f 0 "$half" -o "site/img/$name@1x.webp"
  cp "$half" "site/img/$name.png"
done
ls -la site/img/sky-*
