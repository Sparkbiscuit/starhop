"""One-shots cut from Apple Loops: kicks tuned to the key, single hits, vocal syllables."""
from __future__ import annotations

import numpy as np

import loops
from loops import SR


def resample(x, factor):
    """Play x `factor` times faster (pitch up by factor, shorter)."""
    n = int(len(x) / factor)
    return np.interp(np.arange(n) * factor, np.arange(len(x)), x)


def fundamental(x, lo=30.0, hi=200.0):
    X = np.abs(np.fft.rfft(x * np.hanning(len(x)), 1 << 16))
    f = np.fft.rfftfreq(1 << 16, 1 / SR)
    k = (f > lo) & (f < hi)
    return float(f[k][np.argmax(X[k])])


def kick(name, to_hz=None, length=0.42, beat=0):
    """The first hit of a solo-kick loop, optionally retuned so its body sits at `to_hz`."""
    lp = loops.load(name)
    m = lp.mono()[lp.beat(beat):lp.beat(beat + 1)]
    a = int(np.argmax(np.abs(m) > 0.05 * np.abs(m).max()))
    x = m[max(0, a - 16):]
    if to_hz:
        f = fundamental(x[int(0.03 * SR):int(0.15 * SR)])
        x = resample(x, to_hz / f)
    n = min(len(x), int(length * SR))
    x = x[:n].copy()
    fo = int(0.06 * SR)
    x[-fo:] *= np.linspace(1, 0, fo) ** 2
    return x / np.abs(x).max()


def cut(lp: loops.Loop, b0, nb, fade_in=0.003, fade_out=0.02, semis=0.0):
    """A stereo slice by beats with short fades; optionally re-pitched by resampling (tape style)."""
    s = lp.slice(b0, nb)
    l, r = s.l.copy(), s.r.copy()
    if semis:
        f = 2 ** (semis / 12)
        l, r = resample(l, f), resample(r, f)
    fi, fo = int(fade_in * SR), int(fade_out * SR)
    for arr in (l, r):
        if fi:
            arr[:fi] *= np.linspace(0, 1, fi)
        if fo and fo < len(arr):
            arr[-fo:] *= np.linspace(1, 0, fo)
    return l, r
