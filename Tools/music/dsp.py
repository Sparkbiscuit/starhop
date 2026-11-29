"""Signal processing for the launch music: oscillators, envelopes, filters, delay, reverb, dynamics.

Everything is synthesised from nothing. The recursive loops live in dsp.c, compiled here with cc on
first use (into build/music/), and everything else is numpy. Signals are float64 numpy arrays at SR.
"""
from __future__ import annotations

import ctypes
import hashlib
import os
import subprocess

import numpy as np

SR = 48000
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BUILD = os.path.join(ROOT, "build", "music")


def _load():
    src = os.path.join(HERE, "dsp.c")
    digest = hashlib.sha1(open(src, "rb").read()).hexdigest()[:10]
    os.makedirs(BUILD, exist_ok=True)
    lib = os.path.join(BUILD, f"libstarhopdsp-{digest}.dylib")
    if not os.path.exists(lib):
        subprocess.check_call(["cc", "-O2", "-shared", "-fPIC", "-o", lib, src])
    return ctypes.CDLL(lib)


_lib = _load()
_D = ctypes.POINTER(ctypes.c_double)


def _p(a: np.ndarray):
    return a.ctypes.data_as(_D)


def _c(a) -> np.ndarray:
    return np.ascontiguousarray(a, dtype=np.float64)


_lib.svf.argtypes = [_D, _D, ctypes.c_long, _D, ctypes.c_double, ctypes.c_int, ctypes.c_double]
_lib.biquad.argtypes = [_D, _D, ctypes.c_long] + [ctypes.c_double] * 5
_lib.pingpong.argtypes = [_D, _D, _D, _D, ctypes.c_long] + [ctypes.c_double] * 5
_lib.delay_fb.argtypes = [_D, _D, ctypes.c_long] + [ctypes.c_double] * 4
_lib.comp_gain.argtypes = [_D, _D, ctypes.c_long] + [ctypes.c_double] * 6
_lib.limiter_gain.argtypes = [_D, _D, ctypes.c_long, ctypes.c_double, ctypes.c_long,
                              ctypes.c_double, ctypes.c_double]

MODES = {"lp": 0, "hp": 1, "bp": 2, "notch": 3}


# ---------------------------------------------------------------- filters

def svf(x, cutoff, res=0.0, mode="lp"):
    """State-variable filter; cutoff is a number or a per-sample array in Hz."""
    x = _c(x)
    n = len(x)
    c = _c(np.broadcast_to(np.asarray(cutoff, dtype=np.float64), (n,)))
    y = np.zeros(n)
    _lib.svf(_p(x), _p(y), n, _p(c), float(res), MODES[mode], float(SR))
    return y


def biquad(x, b, a):
    x = _c(x)
    y = np.zeros(len(x))
    _lib.biquad(_p(x), _p(y), len(x), b[0], b[1], b[2], a[1], a[2])
    return y


def peaking(f0, gain_db, q):
    A = 10 ** (gain_db / 40)
    w = 2 * np.pi * f0 / SR
    al = np.sin(w) / (2 * q)
    b = [1 + al * A, -2 * np.cos(w), 1 - al * A]
    a = [1 + al / A, -2 * np.cos(w), 1 - al / A]
    return [v / a[0] for v in b], [1.0, a[1] / a[0], a[2] / a[0]]


def shelf(f0, gain_db, high=True, s=0.8):
    A = 10 ** (gain_db / 40)
    w = 2 * np.pi * f0 / SR
    al = np.sin(w) / 2 * np.sqrt((A + 1 / A) * (1 / s - 1) + 2)
    cw = np.cos(w)
    sq = 2 * np.sqrt(A) * al
    if high:
        b = [A * ((A + 1) + (A - 1) * cw + sq), -2 * A * ((A - 1) + (A + 1) * cw), A * ((A + 1) + (A - 1) * cw - sq)]
        a = [(A + 1) - (A - 1) * cw + sq, 2 * ((A - 1) - (A + 1) * cw), (A + 1) - (A - 1) * cw - sq]
    else:
        b = [A * ((A + 1) - (A - 1) * cw + sq), 2 * A * ((A - 1) - (A + 1) * cw), A * ((A + 1) - (A - 1) * cw - sq)]
        a = [(A + 1) + (A - 1) * cw + sq, -2 * ((A - 1) + (A + 1) * cw), (A + 1) + (A - 1) * cw - sq]
    return [v / a[0] for v in b], [1.0, a[1] / a[0], a[2] / a[0]]


def butter_hp(f0, q=0.7071):
    w = 2 * np.pi * f0 / SR
    al = np.sin(w) / (2 * q)
    cw = np.cos(w)
    b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
    a = [1 + al, -2 * cw, 1 - al]
    return [v / a[0] for v in b], [1.0, a[1] / a[0], a[2] / a[0]]


def eq(x, *stages):
    for b, a in stages:
        x = biquad(x, b, a)
    return x


def fft_filter(x, fn):
    """Zero-phase filter by an arbitrary magnitude response fn(freqs_hz) -> gain."""
    n = len(x)
    m = 1 << int(np.ceil(np.log2(n + 1)))
    X = np.fft.rfft(x, m)
    f = np.fft.rfftfreq(m, 1 / SR)
    return np.fft.irfft(X * fn(f), m)[:n]


def onepole(x, hz):
    return svf(x, hz, 0.0, "lp")


# ---------------------------------------------------------------- oscillators

def phase_from_freq(freq, n, phase0=0.0):
    f = np.broadcast_to(np.asarray(freq, dtype=np.float64), (n,))
    ph = phase0 + np.cumsum(f) / SR
    ph = np.concatenate([[phase0], ph[:-1]])
    return ph, f


def _polyblep(t, dt):
    out = np.zeros_like(t)
    m = t < dt
    tt = t[m] / dt[m]
    out[m] = tt + tt - tt * tt - 1.0
    m2 = t > 1.0 - dt
    tt = (t[m2] - 1.0) / dt[m2]
    out[m2] = tt * tt + tt + tt + 1.0
    return out


def saw(freq, n, phase0=0.0):
    ph, f = phase_from_freq(freq, n, phase0)
    t = ph % 1.0
    dt = np.abs(f) / SR
    return 2.0 * t - 1.0 - _polyblep(t, dt)


def square(freq, n, phase0=0.0, pw=0.5):
    ph, f = phase_from_freq(freq, n, phase0)
    t = ph % 1.0
    dt = np.abs(f) / SR
    y = np.where(t < pw, 1.0, -1.0)
    y += _polyblep(t, dt)
    y -= _polyblep((t + 1.0 - pw) % 1.0, dt)
    return y


def sine(freq, n, phase0=0.0):
    ph, _ = phase_from_freq(freq, n, phase0)
    return np.sin(2 * np.pi * ph)


def tri(freq, n, phase0=0.0):
    ph, _ = phase_from_freq(freq, n, phase0)
    t = (ph + 0.25) % 1.0
    return 4.0 * np.abs(t - 0.5) - 1.0


def mtof(m):
    return 440.0 * 2 ** ((np.asarray(m, dtype=np.float64) - 69) / 12)


# ---------------------------------------------------------------- envelopes

def adsr(n, a, d, s, r, gate, curve=4.0):
    """Exponential-ish ADSR in seconds; gate is the note length in seconds; n total samples."""
    t = np.arange(n) / SR
    env = np.zeros(n)
    a = max(a, 1e-4)
    att = t < a
    env[att] = (t[att] / a) ** 0.9
    dec = (t >= a)
    env[dec] = s + (1 - s) * np.exp(-(t[dec] - a) / max(d, 1e-4))
    g = min(gate, n / SR)
    rel = t >= g
    if np.any(rel):
        gi = min(int(g * SR), n - 1)
        level = env[gi]
        env[rel] = level * np.exp(-(t[rel] - g) / max(r, 1e-4) * 1.0)
    return env


def fade(x, fin=0.002, fout=0.004):
    """Raised-cosine edges so no note starts or ends with a step."""
    n = len(x)
    a = min(int(fin * SR), n // 2)
    b = min(int(fout * SR), n // 2)
    if a > 0:
        x[:a] *= 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a))
    if b > 0:
        x[n - b:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, b))
    return x


# ---------------------------------------------------------------- stereo and placement

class Bus:
    """A stereo buffer that notes are added into at sample positions."""

    def __init__(self, n):
        self.l = np.zeros(n)
        self.r = np.zeros(n)
        self.n = n

    def add(self, start, sig, pan=0.0, gain=1.0, width_r=None):
        """Mono sig at sample `start`, equal-power pan -1..1; or (l, r) tuple."""
        if start >= self.n:
            return
        if isinstance(sig, tuple):
            l, r = sig
        else:
            th = (pan + 1) * np.pi / 4
            l, r = sig * np.cos(th) * np.sqrt(2), sig * np.sin(th) * np.sqrt(2)
        if start < 0:
            l, r = l[-start:], r[-start:]
            start = 0
        m = min(len(l), self.n - start)
        if m <= 0:
            return
        self.l[start:start + m] += l[:m] * gain
        self.r[start:start + m] += r[:m] * gain

    def mix(self, other, gain=1.0):
        self.l += other.l * gain
        self.r += other.r * gain

    def scaled(self, g):
        b = Bus(self.n)
        b.l = self.l * g
        b.r = self.r * g
        return b

    def apply(self, fn):
        self.l = fn(self.l)
        self.r = fn(self.r)
        return self

    def gain_curve(self, g):
        self.l = self.l * g
        self.r = self.r * g
        return self

    def copy(self):
        b = Bus(self.n)
        b.l = self.l.copy()
        b.r = self.r.copy()
        return b


def widen(l, r, amount):
    """Mid/side width: 1 unchanged, >1 wider."""
    m = 0.5 * (l + r)
    s = 0.5 * (l - r) * amount
    return m + s, m - s


def haas(x, ms=12.0, pan_side=1):
    d = int(ms * 0.001 * SR)
    y = np.concatenate([np.zeros(d), x[:len(x) - d]])
    return (x, y) if pan_side > 0 else (y, x)


def chorus(x, rate=0.6, depth_ms=2.5, base_ms=9.0, phase=0.0):
    n = len(x)
    t = np.arange(n) / SR
    d = (base_ms + depth_ms * np.sin(2 * np.pi * rate * t + phase)) * 0.001 * SR
    idx = np.arange(n) - d
    return np.interp(idx, np.arange(n), x, left=0.0)


# ---------------------------------------------------------------- delay and reverb

def pingpong(l, r, delay_samples, fb, lp=0.0, hp=0.0):
    l = _c(l)
    r = _c(r)
    n = len(l)
    yl = np.zeros(n)
    yr = np.zeros(n)
    _lib.pingpong(_p(l), _p(r), _p(yl), _p(yr), n, float(delay_samples), float(fb), float(lp), float(hp), float(SR))
    return yl, yr


def delay_fb(x, delay_samples, fb, lp=0.0):
    x = _c(x)
    y = np.zeros(len(x))
    _lib.delay_fb(_p(x), _p(y), len(x), float(delay_samples), float(fb), float(lp), float(SR))
    return y


def make_ir(t60=1.8, predelay=0.02, seed=1, size=1.0, damp=1.0, early=0.6):
    """A stereo reverb impulse response made from noise: early reflections, then a dense tail
    whose high frequencies die faster than its lows. Returns (irl, irr)."""
    rng = np.random.default_rng(seed)
    length = int((t60 * 1.15 + predelay) * SR)
    t = np.arange(length) / SR
    out = []
    for ch in range(2):
        noise = rng.standard_normal(length)
        m = 1 << int(np.ceil(np.log2(length)))
        X = np.fft.rfft(noise, m)
        f = np.fft.rfftfreq(m, 1 / SR)
        tail = np.zeros(length)
        bands = [(0, 220, 1.25), (220, 1800, 1.0), (1800, 5500, 0.72 / damp), (5500, SR, 0.42 / damp)]
        for lo, hi, k in bands:
            mask = ((f >= lo) & (f < hi)).astype(float)
            # soft band edges
            mask = np.convolve(mask, np.hanning(64) / np.hanning(64).sum(), mode="same")
            b = np.fft.irfft(X * mask, m)[:length]
            tail += b * np.exp(-6.91 * t / (t60 * k))
        # density build-up after the predelay
        onset = np.clip((t - predelay) / (0.06 * size), 0, 1) ** 2
        tail *= onset
        tail[t < predelay] = 0
        # early reflections
        er = np.zeros(length)
        for i in range(14):
            dt = predelay * 0.4 + rng.uniform(0.004, 0.075) * size
            gi = int(dt * SR)
            if gi < length:
                er[gi] += rng.uniform(0.3, 1.0) * (1 if rng.random() > 0.5 else -1) * np.exp(-dt * 18)
        er = svf(er, 6500, 0.0, "lp")
        ir = tail / np.sqrt(np.sum(tail ** 2) + 1e-12) + early * er / np.sqrt(np.sum(er ** 2) + 1e-12) * 0.5
        out.append(ir)
    return out[0], out[1]


def convolve(x, ir):
    n = len(x) + len(ir) - 1
    m = 1 << int(np.ceil(np.log2(n)))
    y = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)
    return y[:len(x)]


def reverb(bus: Bus, ir, mono_in=False, hp=220.0) -> Bus:
    """The wet signal only; its lows are cut (hp, Hz) so the tail doesn't muddy the mix."""
    irl, irr = ir
    out = Bus(bus.n)
    if mono_in:
        m = 0.5 * (bus.l + bus.r)
        out.l = convolve(m, irl)
        out.r = convolve(m, irr)
    else:
        # each side feeds both outputs, mostly its own
        out.l = convolve(bus.l, irl) * 0.8 + convolve(bus.r, irr) * 0.2
        out.r = convolve(bus.r, irr) * 0.8 + convolve(bus.l, irl) * 0.2
    if hp:
        out.l = svf(out.l, hp, 0.0, "hp")
        out.r = svf(out.r, hp, 0.0, "hp")
    return out


# ---------------------------------------------------------------- dynamics

def comp_gain(det, thresh_db, ratio, knee_db=6.0, attack_ms=10.0, release_ms=120.0):
    det = _c(det)
    g = np.zeros(len(det))
    _lib.comp_gain(_p(det), _p(g), len(det), thresh_db, ratio, knee_db, attack_ms, release_ms, float(SR))
    return g


def limiter_gain(peak, ceiling, look=144, release_ms=90.0):
    peak = _c(peak)
    g = np.zeros(len(peak))
    _lib.limiter_gain(_p(peak), _p(g), len(peak), float(ceiling), int(look), float(release_ms), float(SR))
    return g


def oversample4(x, taps_per_phase=32):
    """4x upsampled copy of x (windowed-sinc polyphase), for true-peak estimates."""
    L = 4
    N = taps_per_phase * L
    k = np.arange(N) - (N - 1) / 2
    h = np.sinc(k / L) * np.kaiser(N, 8.0)
    h *= L / h.sum()
    up = np.zeros(len(x) * L)
    up[::L] = x
    y = np.convolve(up, h, mode="full")
    d = (N - 1) // 2
    return y[d:d + len(up)]


def true_peak_env(l, r):
    """Per-sample true-peak estimate of a stereo signal (max of the 4x upsampled |L|,|R|)."""
    pl = np.abs(oversample4(l)).reshape(-1, 4).max(axis=1)
    pr = np.abs(oversample4(r)).reshape(-1, 4).max(axis=1)
    p = np.maximum(pl, pr)
    # an inter-sample peak between n and n+1 belongs to both
    p = np.maximum(p, np.concatenate([p[1:], [0]]))
    return np.maximum(p, np.maximum(np.abs(l), np.abs(r)))


def sidechain_env(n, hits, depth_db=8.0, attack=0.002, hold=0.01, release=0.16, curve=2.0):
    """A ducking gain curve: drops by depth_db at each hit time (samples) and recovers."""
    g = np.ones(n)
    rel_n = int(release * SR)
    att_n = max(1, int(attack * SR))
    hold_n = int(hold * SR)
    floor = 10 ** (-depth_db / 20)
    shape_att = np.linspace(1, floor, att_n)
    shape_rel = floor + (1 - floor) * (np.linspace(0, 1, rel_n) ** (1 / curve))
    shape = np.concatenate([np.full(hold_n, floor), shape_rel])
    for h in hits:
        s0 = h - att_n
        seg = np.concatenate([shape_att, shape])
        a = max(0, s0)
        b = min(n, s0 + len(seg))
        if b <= a:
            continue
        g[a:b] = np.minimum(g[a:b], seg[a - s0:b - s0])
    return g


def soft_clip(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)
