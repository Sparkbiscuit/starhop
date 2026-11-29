"""The instruments, each a function that returns one hit or one note as samples.

Drums: kicks with pitch and amplitude envelopes and a click, a clap and snare from shaped noise and a
tone, finger snaps, a shaker, hats and a crash from filtered noise and a cluster of square waves.
Tonal: an FM electric piano, a whistle, two basses, a supersaw, a pluck. Nothing is sampled.
"""
from __future__ import annotations

import numpy as np

from dsp import (SR, adsr, fade, mtof, saw, sine, soft_clip, square, svf, tri)


def _t(n):
    return np.arange(n) / SR


# ---------------------------------------------------------------- drums

def kick_soft(vel=1.0, length=0.5):
    """Say It Slower's kick: round, low click, longer body."""
    n = int(length * SR)
    t = _t(n)
    f = 52 + 95 * np.exp(-t / 0.028) + 30 * np.exp(-t / 0.09)
    ph = np.cumsum(f) / SR
    body = np.sin(2 * np.pi * ph)
    amp = np.where(t < 0.02, 1.0, np.exp(-(t - 0.02) / 0.19))
    amp *= np.minimum(1.0, t / 0.0015 + 0.15)
    click = np.random.default_rng(7).standard_normal(n) * np.exp(-t / 0.0012)
    click = svf(click, 2200, 0.1, "lp")
    sig = soft_clip(body * amp * 1.3, 1.4) + click * 0.18
    # a hint of second harmonic so it reads on small speakers
    sig += 0.12 * np.sin(4 * np.pi * ph) * amp * np.exp(-t / 0.08)
    return fade(sig * vel, 0.0, 0.01)


def kick_punch(vel=1.0, length=0.42):
    """Cherry Lights' kick: punchy pitch drop, short hold, a click on top."""
    n = int(length * SR)
    t = _t(n)
    f = 49 + 210 * np.exp(-t / 0.010) + 55 * np.exp(-t / 0.045)
    ph = np.cumsum(f) / SR
    body = np.sin(2 * np.pi * ph)
    amp = np.where(t < 0.035, 1.0, np.exp(-(t - 0.035) / 0.16))
    amp *= np.minimum(1.0, t / 0.0008 + 0.2)
    rng = np.random.default_rng(11)
    click = rng.standard_normal(n) * np.exp(-t / 0.0016)
    click = svf(click, 1800, 0.1, "hp") * 0.5 + svf(click, 5000, 0.2, "lp") * 0.4
    blip = np.sin(2 * np.pi * 3100 * t) * np.exp(-t / 0.0025)
    sig = soft_clip(body * amp * 1.9, 2.2) * 0.85 + click * 0.35 + blip * 0.12
    return fade(sig * vel, 0.0, 0.01)


def snap(vel, rng, length=0.22):
    """A finger snap: a quiet slip, then a bright crack and a short skin. Returns (sig, pre)."""
    pre = int(0.006 * SR)
    n = int(length * SR) + pre
    t = _t(n)
    noise = rng.standard_normal(n)
    slip = np.zeros(n)
    slip[:pre + 1] = 1.0
    slip_env = np.exp(-t / 0.002) * slip
    tm = np.maximum(t - pre / SR, 0)
    on = (t >= pre / SR).astype(float)
    crack = svf(noise, 2700, 0.55, "bp") * np.exp(-tm / 0.016) * on
    skin = svf(noise, 1250, 0.35, "bp") * np.exp(-tm / 0.035) * on
    sig = crack * 1.0 + skin * 0.45 + svf(noise, 3500, 0.2, "bp") * slip_env * 0.25
    sig = svf(sig, 380, 0.0, "hp")
    return fade(sig * vel * 1.6, 0.0005, 0.01), pre


def shaker(vel, rng, length=0.09):
    n = int(length * SR)
    t = _t(n)
    noise = rng.standard_normal(n)
    env = (1 - np.exp(-t / 0.004)) * np.exp(-t / 0.028)
    sig = svf(noise, 6800, 0.35, "bp") + 0.4 * svf(noise, 9000, 0.0, "hp")
    sig = svf(sig, 3800, 0.0, "hp")
    return fade(sig * env * vel, 0.0005, 0.006)


def clap(vel, rng, length=0.45):
    """A clap (four noise bursts, then a tail) layered over a snare (noise plus tone). Returns
    (sig, pre): the loudest burst is `pre` samples in, so it lands on the beat."""
    n = int(length * SR)
    t = _t(n)
    noise = rng.standard_normal(n)
    bursts = np.zeros(n)
    times = [0.0, 0.0085, 0.017, 0.026]
    amps = [0.65, 0.8, 0.7, 1.0]
    for bt, ba in zip(times, amps):
        tt = t - bt
        m = tt >= 0
        bursts[m] += ba * np.exp(-tt[m] / 0.0032)
    tail_t = np.maximum(t - 0.026, 0)
    tail = np.exp(-tail_t / 0.085) * (t >= 0.026)
    env = np.maximum(bursts, tail * 0.75)
    c = svf(noise, 1350, 0.42, "bp") * 1.4 + svf(noise, 2600, 0.2, "bp") * 0.5
    c = svf(c, 550, 0.0, "hp") * env
    # snare layer, starting with the last burst
    st = tail_t
    on = (t >= 0.026).astype(float)
    tone = (np.sin(2 * np.pi * (182 * st + 20 * 0.02 * (1 - np.exp(-st / 0.02)))) * np.exp(-st / 0.055) * 0.55
            + np.sin(2 * np.pi * 331 * st) * np.exp(-st / 0.03) * 0.25) * on
    sn = svf(rng.standard_normal(n), 2400, 0.0, "hp") * np.exp(-st / 0.12) * on * 0.6
    sig = c + tone * 0.9 + sn
    return fade(sig * vel, 0.0003, 0.02), int(0.026 * SR)


def snare(vel, rng, pitch=1.0, length=0.2):
    """A tight snare for rolls and fills."""
    n = int(length * SR)
    t = _t(n)
    tone = (np.sin(2 * np.pi * 195 * pitch * t) * np.exp(-t / 0.04) * 0.6
            + np.sin(2 * np.pi * 340 * pitch * t) * np.exp(-t / 0.022) * 0.3)
    noise = rng.standard_normal(n)
    sn = (svf(noise, 3000 * pitch, 0.1, "hp") * 0.6 + svf(noise, 1500 * pitch, 0.3, "bp") * 0.5) * np.exp(-t / 0.075)
    sig = (tone + sn) * np.minimum(1, t / 0.0005)
    return fade(sig * vel, 0.0, 0.01)


_METAL = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]


def _metal(n, scale=1.0, rng=None):
    ph0 = rng.random(6) if rng is not None else np.zeros(6)
    return sum(square(f * scale, n, p) for f, p in zip(_METAL, ph0)) / 6.0


def hat(vel, rng, decay=0.035, length=0.12, bright=1.0):
    n = int(length * SR)
    t = _t(n)
    sig = 0.55 * _metal(n, 1.0, rng) + 0.6 * rng.standard_normal(n)
    sig = svf(sig, 7200 + 900 * bright, 0.25, "hp")
    sig = svf(sig, 11500, 0.15, "lp") * 0.6 + sig * 0.4
    env = np.exp(-t / decay) * np.minimum(1, t / 0.0004)
    return fade(sig * env * vel, 0.0, 0.004)


def crash(rng, length=2.6, decay=0.9, gain=1.0):
    """A crash, stereo: returns (l, r)."""
    n = int(length * SR)
    t = _t(n)
    out = []
    for ch in range(2):
        sig = 0.5 * _metal(n, 1.37 + 0.02 * ch, rng) + 0.8 * rng.standard_normal(n)
        sig = svf(sig, 4200, 0.15, "hp")
        sig = svf(sig, 12500, 0.0, "lp") * 0.7 + sig * 0.3
        env = (np.exp(-t / decay) * 0.85 + 0.15 * np.exp(-t / 0.05)) * np.minimum(1, t / 0.001)
        out.append(fade(sig * env * gain, 0.0, 0.05))
    return out[0], out[1]


def reverse_cymbal(rng, length):
    """A crash played backwards, `length` seconds; its peak is the last sample."""
    l, r = crash(rng, length=length + 0.01, decay=length * 0.42, gain=1.0)
    l, r = l[::-1][-int(length * SR):].copy(), r[::-1][-int(length * SR):].copy()
    ramp = np.linspace(0, 1, len(l)) ** 1.6
    return fade(l * ramp, 0.01, 0.003), fade(r * ramp, 0.01, 0.003)


def riser(rng, length, lo=500, hi=9000, gain=1.0):
    """A noise sweep that rises in pitch and level over `length` seconds. Returns (l, r)."""
    n = int(length * SR)
    x = np.linspace(0, 1, n)
    cut = lo * (hi / lo) ** x
    out = []
    for ch in range(2):
        noise = rng.standard_normal(n)
        sig = svf(noise, cut, 0.45, "bp")
        out.append(fade(sig * (x ** 2.2) * gain, 0.01, 0.004))
    return out[0], out[1]


# ---------------------------------------------------------------- tonal

def ep_note(m, vel, dur, rng, tail=1.4):
    """A round electric piano: a 1:1 FM pair whose index falls (the bark), a soft tine on top."""
    f = float(mtof(m))
    n = int((dur + tail) * SR)
    t = _t(n)
    det = 1 + rng.uniform(-0.0006, 0.0006)
    idx = (0.6 + 2.1 * vel) * np.exp(-t / 0.3) + 0.3
    mod = np.sin(2 * np.pi * f * det * t + rng.random() * 6.28)
    car = np.sin(2 * np.pi * f * t + idx * mod)
    tine = (np.sin(2 * np.pi * f * 4.0 * t) * np.exp(-t / 0.05) * 0.15
            + np.sin(2 * np.pi * f * 13.95 * t) * np.exp(-t / 0.014) * 0.06) * vel
    body = np.sin(2 * np.pi * f * 2.0 * t) * np.exp(-t / 0.6) * 0.06
    decay = 1.9 * (261.0 / f) ** 0.35
    amp = np.exp(-t / decay) * np.minimum(1.0, t / 0.0018)
    rel = np.where(t > dur, np.exp(-(t - dur) / 0.16), 1.0)
    sig = (car + tine + body) * amp * rel * (0.25 + 0.75 * vel)
    # a 1:1 FM pair has a sideband at 0 Hz: take it out so the bark doesn't thump
    sig = svf(sig, max(30.0, 0.5 * f), 0.0, "hp")
    return fade(sig, 0.0, 0.02)


def whistle(notes, n, rng, scoop=0.5, glide=0.05, vib_rate=5.3, vib_depth=0.2):
    """A whistled line. notes: list of (start_sample, midi, dur_samples, vel). Returns mono n samples.
    Legato notes glide; detached notes scoop up into pitch. Vibrato fades in on held notes."""
    pitch = np.zeros(n)
    amp = np.zeros(n)
    vib_amt = np.zeros(n)
    notes = sorted(notes)
    prev_end, prev_m = -10 ** 9, None
    for i, (s, m, d, v) in enumerate(notes):
        e = min(n, s + d)
        if s >= n:
            break
        seg = np.arange(s, e)
        tt = (seg - s) / SR
        legato = prev_m is not None and s - prev_end < int(0.03 * SR)
        if legato:
            p = m + (prev_m - m) * np.exp(-tt / (glide / 3))
        else:
            p = m - scoop * np.exp(-tt / 0.03)
        pitch[s:e] = p
        att = 0.012 if legato else 0.018
        a = np.minimum(1.0, tt / att) * v
        rel_n = int(0.05 * SR)
        a_end = np.ones(len(seg))
        if len(seg) > rel_n:
            a_end[-rel_n:] = np.linspace(1, 0.0, rel_n) ** 1.5
        amp[s:e] = np.maximum(amp[s:e], a * a_end)
        vib_amt[s:e] = np.clip((tt - 0.16) / 0.25, 0, 1)
        # hold pitch through the gap so a following glide starts from here
        if i + 1 < len(notes):
            nxt = notes[i + 1][0]
            if nxt > e:
                pitch[e:min(n, nxt)] = m
        else:
            pitch[e:] = m
        prev_end, prev_m = e, m
    pitch[pitch == 0] = notes[0][1] if notes else 60
    t = np.arange(n) / SR
    vib = vib_depth * vib_amt * np.sin(2 * np.pi * vib_rate * t + rng.random() * 6.28)
    drift = 0.04 * np.sin(2 * np.pi * 0.37 * t)
    f = mtof(pitch + vib + drift)
    ph = np.cumsum(f) / SR
    tone = np.sin(2 * np.pi * ph) + 0.06 * np.sin(4 * np.pi * ph) + 0.015 * np.sin(6 * np.pi * ph)
    amp_s = svf(amp, 120, 0.0, "lp")
    noise = rng.standard_normal(n)
    breath = svf(noise, f, 0.92, "bp") * 0.07 + svf(noise, 5500, 0.0, "hp") * 0.012
    flutter = 1 + 0.03 * svf(rng.standard_normal(n), 8, 0.0, "lp") * 8
    return (tone * flutter + breath) * amp_s


def pluck_bass(m, vel, dur, rng, tail=0.3):
    """Say It Slower's plucked bass: a filtered saw and triangle with a sine underneath."""
    f = float(mtof(m))
    n = int((dur + tail) * SR)
    t = _t(n)
    ph0 = rng.random()
    osc = 0.55 * saw(f, n, ph0) + 0.6 * tri(f, n, ph0)
    cut = 140 + 3.0 * f + 1900 * vel * np.exp(-t / 0.075)
    osc = svf(osc, cut, 0.22, "lp")
    sub = np.sin(2 * np.pi * f * t) * 0.65
    amp = np.exp(-t / 0.55) * np.minimum(1, t / 0.0025)
    rel = np.where(t > dur, np.exp(-(t - dur) / 0.035), 1.0)
    sig = soft_clip((osc + sub) * amp * rel * 0.9, 1.3)
    return fade(sig * vel, 0.0, 0.01)


def octave_bass(m, vel, dur, rng, tail=0.06):
    """Cherry Lights' bass: two saws a hair apart and a sine sub, a quick filter blip, driven."""
    f = float(mtof(m))
    n = int((dur + tail) * SR)
    t = _t(n)
    osc = 0.5 * saw(f, n, rng.random()) + 0.5 * saw(f * 1.004, n, rng.random())
    cut = 260 + 2.2 * f + 2600 * vel * np.exp(-t / 0.055)
    osc = svf(osc, cut, 0.3, "lp")
    sub = np.sin(2 * np.pi * f * t) * 0.7
    amp = np.exp(-t / 0.9) * np.minimum(1, t / 0.0015)
    rel = np.where(t > dur, np.exp(-(t - dur) / 0.018), 1.0)
    sig = soft_clip((osc * 0.8 + sub) * amp * rel, 1.8)
    return fade(sig * vel, 0.0, 0.008)


def supersaw(midis, dur, rng, voices=7, detune=0.16, attack=0.02, release=0.35, cutoff=3000.0,
             res=0.15, spread=0.85, decay=None, sustain=1.0):
    """Detuned saws, voices spread across the stereo field. cutoff may be an array (len n)."""
    n = int((dur + release * 2.5) * SR)
    t = _t(n)
    offs = np.linspace(-1, 1, voices)
    l = np.zeros(n)
    r = np.zeros(n)
    for m in midis:
        f = float(mtof(m))
        for k, o in enumerate(offs):
            cents = detune * 100 * (o + rng.uniform(-0.08, 0.08))
            g = 1.0 if abs(o) < 1e-6 else 0.72
            x = saw(f * 2 ** (cents / 1200), n, rng.random()) * g
            pan = o * spread
            th = (pan + 1) * np.pi / 4
            l += x * np.cos(th)
            r += x * np.sin(th)
    norm = 1.0 / (len(midis) * voices) ** 0.5
    if decay is None:
        env = adsr(n, attack, 0.3, sustain, release, dur)
    else:
        env = adsr(n, attack, decay, sustain, release, dur)
    if np.ndim(cutoff) == 0:
        c = cutoff
    else:
        c = np.asarray(cutoff)[:n]
        if len(c) < n:
            c = np.concatenate([c, np.full(n - len(c), c[-1])])
    l = svf(l * norm, c, res, "lp") * env
    r = svf(r * norm, c, res, "lp") * env
    return fade(l, 0.0, 0.02), fade(r, 0.0, 0.02)


def pluck_lead(m, vel, dur, rng, tail=0.45):
    """A bright pluck: two detuned saws and a square an octave up through a snapping filter."""
    f = float(mtof(m))
    n = int((dur + tail) * SR)
    t = _t(n)
    osc = (saw(f * 1.004, n, rng.random()) + saw(f * 0.996, n, rng.random())) * 0.5 \
        + 0.3 * square(f * 2, n, rng.random(), 0.4)
    cut = 950 + 7200 * vel * np.exp(-t / 0.10)
    osc = svf(osc, cut, 0.32, "lp")
    bell = np.sin(2 * np.pi * 2 * f * t) * np.exp(-t / 0.06) * 0.22 + np.sin(2 * np.pi * 4 * f * t) * np.exp(-t / 0.02) * 0.08
    amp = np.exp(-t / 0.30) * np.minimum(1, t / 0.0012)
    rel = np.where(t > dur, np.exp(-(t - dur) / 0.06), 1.0)
    sig = (osc + bell) * amp * rel
    return fade(sig * vel, 0.0, 0.01)
