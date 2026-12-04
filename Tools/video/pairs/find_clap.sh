#!/usr/bin/env bash
# Where the sync clap is in a clip's sound (docs/marketing/plan.md, the filming session): the loudest short burst
# in the first SEARCH seconds (default 30), printed as seconds from the clip's start. Use the phone clip's time
# with the moment the clap shows in the Mac's screen recording to get pair_clip.sh's OFFSET (recording - phone).
#
#   Tools/video/pairs/find_clap.sh <clip> [search seconds]
set -euo pipefail
clip=${1:?clip}; search=${2:-30}
ffmpeg -hide_banner -loglevel error -t "$search" -i "$clip" -vn -ac 1 -ar 8000 -f s16le - | python3 -c '
import sys, struct
data = sys.stdin.buffer.read()
n = len(data) // 2
samples = struct.unpack("<%dh" % n, data[:n * 2])
win = 80   # 10 ms at 8 kHz
best, at = 0, 0
for i in range(0, n - win, win):
    e = sum(abs(s) for s in samples[i:i + win])
    if e > best: best, at = e, i
print("clap at %.3f s (peak window energy %d)" % (at / 8000.0, best))
'
