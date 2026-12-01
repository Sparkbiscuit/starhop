#!/usr/bin/env python3
"""The social cut's music: the approved 25-second edit, opened one beat before bar 11 so the drop has room.

    /usr/bin/python3 Tools/video/music.py <music root> <out.wav> <seconds> [<start beat> <fade seconds>]

The App Preview (Tools/video/preview.sh) opens at bar 7 instead: start beat 23.95, the piano's chord being struck
24 ms ahead of the bar, so the cut takes its attack. It runs on through the edit's button and lets it ring.

<music root> is build/music/v3 in the main checkout. Nick asked for about two more seconds before the drop
(2026-11-30). The 25-second edit (starhop-v3-social-25) starts on bar 12; the full sync take (the master) has the
bars before it. So the cut takes the master's stems from bar 10 beat 4 up to bar 12, and the edit's stems from
there on: the drop moves from 1.90 s to 4.29 s, still inside the first five seconds.

- **Why bar 10 beat 4.** The kick lands on it and the far vocal's next word starts 20 ms after; before it the vocal
  is a tail at -60 dB. Bar 11's downbeat would start mid-word (the music notes), and bar 10's would put the drop at
  6.2 s.
- **The join.** The two sources agree to within -55 dB over bar 12 (the edit's master gain is the take's), so a
  10 ms linear crossfade, after the edit's own 2 ms entry, makes it seamless.
- **The ends.** A 3 ms entry under the kick, and a fade over the last half second so the file ends silent.

Stems sum to their master exactly, so their sum is the mix.
"""
import os
import subprocess
import sys

import numpy as np

SR = 48000
BEAT = 60 / 126
STEMS = ["kick", "drums", "bass", "keys", "vocals", "vocal-chops", "fx", "reverb-delay"]


def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").reshape(-1, 2).astype(np.float64)


def mix(folder):
    return sum(load(os.path.join(folder, s + ".wav")) for s in STEMS)


def main(root, out, seconds, start_beat=39.0, fade=0.5):
    take = mix(os.path.join(root, "master", "stems", "starhop-v3-808-sync"))
    edit = mix(os.path.join(root, "stems", "starhop-v3-social-25"))
    start = int(start_beat * BEAT * SR)           # the social cut: bar 10 beat 4 (39 beats in)
    bar12 = 1005714                               # bar 12 in the take: where the edit's first sample sits
    a, b, n = int(0.005 * SR), int(0.015 * SR), int(0.010 * SR)
    head = take[start:bar12 + b].copy()           # to 15 ms past bar 12
    tail = edit[a:].copy()                        # from 5 ms past bar 12 (after the edit's 2 ms entry)
    ramp = np.linspace(0, 1, n)[:, None]
    head[-n:] = head[-n:] * (1 - ramp) + tail[:n] * ramp
    song = np.concatenate([head, tail[n:]])
    song = song[:int(seconds * SR)]
    song[:int(0.003 * SR)] *= np.linspace(0, 1, int(0.003 * SR))[:, None]
    f = int(fade * SR)
    song[-f:] *= np.linspace(1, 0, f)[:, None] ** 2
    os.makedirs(os.path.dirname(out), exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "pcm_s24le", out], input=song.astype("<f4").tobytes(), check=True)
    drop = (bar12 - start) / SR + 1.905
    print(f"music: {len(song) / SR:.2f} s, drop at {drop:.3f} s, peak {20 * np.log10(np.max(np.abs(song))):.1f} dBFS")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], float(sys.argv[3]), *map(float, sys.argv[4:6]))
