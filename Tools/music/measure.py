"""Checks that don't need ears: loudness (ITU-R BS.1770-4 / EBU R128), true peak, DC offset,
clipping, clicks at the hard stop, and where the kicks land against the beat grid.

    /usr/bin/python3 Tools/music/measure.py build/music/preview.wav
"""
from __future__ import annotations

import sys
import wave

import numpy as np

from dsp import SR, biquad, oversample4

# K-weighting at 48 kHz (BS.1770-4, table 1 and 2)
K1 = ([1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585])
K2 = ([1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621])


def kweight(x):
    return biquad(biquad(x, *K1), *K2)


def _block_power(l, r, win, hop):
    zl = kweight(l) ** 2
    zr = kweight(r) ** 2
    z = zl + zr
    c = np.concatenate([[0.0], np.cumsum(z)])
    starts = np.arange(0, len(z) - win + 1, hop)
    return (c[starts + win] - c[starts]) / win, starts


def lufs(l, r):
    """Integrated loudness in LUFS (gated)."""
    p, _ = _block_power(l, r, int(0.4 * SR), int(0.1 * SR))
    if len(p) == 0:
        return -np.inf
    ld = -0.691 + 10 * np.log10(p + 1e-20)
    p1 = p[ld > -70]
    if len(p1) == 0:
        return -np.inf
    rel = -0.691 + 10 * np.log10(p1.mean()) - 10
    p2 = p[(ld > -70) & (ld > rel)]
    return -0.691 + 10 * np.log10(p2.mean())


def short_term(l, r):
    """Short-term loudness (3 s window) every 100 ms: (times of window ends, LUFS)."""
    win = int(3.0 * SR)
    p, starts = _block_power(l, r, win, int(0.1 * SR))
    return (starts + win) / SR, -0.691 + 10 * np.log10(p + 1e-20)


def momentary(l, r):
    win = int(0.4 * SR)
    p, starts = _block_power(l, r, win, int(0.1 * SR))
    return (starts + win) / SR, -0.691 + 10 * np.log10(p + 1e-20)


def lra(l, r):
    t, s = short_term(l, r)
    s = s[s > -70]
    rel = 10 * np.log10(np.mean(10 ** (s / 10))) - 20
    s = s[s > rel]
    return np.percentile(s, 95) - np.percentile(s, 10)


def true_peak_db(l, r):
    tp = max(np.abs(oversample4(l)).max(), np.abs(oversample4(r)).max())
    return 20 * np.log10(tp + 1e-20)


def read_wav(path):
    with wave.open(path, "rb") as w:
        ch, sw, sr, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    assert sr == SR, sr
    if sw == 3:
        b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3)
        x = (b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16))
        x = np.where(x >= 1 << 23, x - (1 << 24), x) / float(1 << 23)
    elif sw == 2:
        x = np.frombuffer(raw, dtype="<i2") / 32768.0
    else:
        raise ValueError(sw)
    x = x.reshape(-1, ch)
    return x[:, 0].astype(np.float64), x[:, 1 if ch > 1 else 0].astype(np.float64), sw, ch


def clicks_at(l, r, s, half=0.01):
    """How far a sample-to-sample step at s stands above the local high-frequency floor (dB)."""
    a, b = max(1, s - int(half * SR)), min(len(l) - 1, s + int(half * SR))
    d = np.abs(np.diff(l[a:b])) + np.abs(np.diff(r[a:b]))
    return 20 * np.log10((d.max() + 1e-12) / (np.median(d) + 1e-12))


def kick_offsets(kick_track, expected, template, search=0.004):
    """For each expected kick sample, the offset (samples) that best matches the template. Both are
    high-passed first, so it is the click that lines up, not the low tails of earlier kicks."""
    from dsp import svf
    kick_track = svf(kick_track, 2500, 0.0, "hp")
    template = svf(np.concatenate([template, np.zeros(200)]), 2500, 0.0, "hp")[:len(template)]
    out = []
    w = int(search * SR)
    m = len(template)
    for e in expected:
        best, best_off = -np.inf, None
        a = e - w
        seg = kick_track[max(0, a):e + w + m]
        if a < 0:
            seg = np.concatenate([np.zeros(-a), seg])
        c = np.correlate(seg, template, mode="valid")
        off = int(np.argmax(c)) - w
        out.append(off)
    return np.array(out)


def report(path):
    l, r, sw, ch = read_wav(path)
    n = len(l)
    print(f"{path}: {n} frames, {n / SR:.3f} s, {sw * 8}-bit, {ch} ch, {SR} Hz")
    print(f"  integrated {lufs(l, r):.2f} LUFS, true peak {true_peak_db(l, r):.2f} dBTP, "
          f"sample peak {20 * np.log10(max(np.abs(l).max(), np.abs(r).max())):.2f} dBFS, LRA {lra(l, r):.1f} LU")
    print(f"  DC offset L {l.mean():+.2e} R {r.mean():+.2e}; samples at full scale: "
          f"{int(np.sum(np.abs(l) > 0.999) + np.sum(np.abs(r) > 0.999))}")


if __name__ == "__main__":
    for p in sys.argv[1:]:
        report(p)
