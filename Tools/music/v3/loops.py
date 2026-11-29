"""Apple Loops as arrangement material: decode, fit to tempo and key, slice by beats, analyse.

Loops are decoded with ffmpeg to 48 kHz stereo float. Tempo changes use atempo (WSOLA); key changes use
resample-then-atempo, so a pitched voice keeps its timing (and its formants move with it, the classic
chopped-vocal sound). Decoded loops are cached under build/music/v3/cache.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from dsp import SR  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BUILD = "/Users/nichris/Desktop/Starhop/build/music/v3"
CACHE = os.path.join(BUILD, "cache")
INDEX = os.path.join(BUILD, "loop-index.json")
NOTES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

_index = None


def index():
    global _index
    if _index is None:
        _index = {}
        for e in json.load(open(INDEX)):
            _index.setdefault(e["name"], e)
    return _index


def info(name):
    return index()[name]


class Loop:
    """A stereo loop fitted to a tempo: l, r arrays, beats, tempo."""

    def __init__(self, l, r, beats, tempo, name=""):
        self.l, self.r, self.beats, self.tempo, self.name = l, r, beats, tempo, name

    @property
    def spb(self):
        return SR * 60.0 / self.tempo

    def beat(self, b):
        return int(round(b * self.spb))

    def slice(self, b0, nb):
        a, z = self.beat(b0), self.beat(b0 + nb)
        return Loop(self.l[a:z].copy(), self.r[a:z].copy(), nb, self.tempo, f"{self.name}[{b0}:{b0 + nb}]")

    def gain(self, g):
        return Loop(self.l * g, self.r * g, self.beats, self.tempo, self.name)

    def mono(self):
        return 0.5 * (self.l + self.r)


def _ff(path, filt):
    cmd = ["ffmpeg", "-v", "error", "-i", path, "-af", filt, "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    a = np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).astype(np.float64)
    return a[:, 0].copy(), a[:, 1].copy()


def load(name, tempo=None, semis=0):
    """The loop `name` fitted to `tempo` (default its own) and shifted by `semis` semitones."""
    e = info(name)
    src_tempo = e["tempo"]
    tempo = tempo or src_tempo
    key = hashlib.sha1(f"{e['path']}|{tempo}|{semis}".encode()).hexdigest()[:16]
    os.makedirs(CACHE, exist_ok=True)
    cp = os.path.join(CACHE, key + ".npy")
    if os.path.exists(cp):
        a = np.load(cp)
        return Loop(a[0].astype(np.float64), a[1].astype(np.float64), e["beats"], tempo, name)
    ratio = tempo / src_tempo          # speed-up factor for time
    p = 2 ** (semis / 12.0)            # pitch factor
    src_sr = 44100
    filt = []
    if semis:
        # resample to raise pitch by p (which also speeds up by p), then undo that speed with atempo
        filt.append(f"asetrate={src_sr * p:.4f}")
        filt.append(f"aresample={src_sr}")
    t = ratio / p if semis else ratio
    while t > 2.0:
        filt.append("atempo=2.0"); t /= 2.0
    while t < 0.5:
        filt.append("atempo=0.5"); t /= 0.5
    if abs(t - 1) > 1e-4:
        filt.append(f"atempo={t:.6f}")
    filt.append(f"aresample={SR}:resampler=soxr" if _has_soxr() else f"aresample={SR}")
    l, r = _ff(e["path"], ",".join(filt))
    n = int(round(e["beats"] * SR * 60.0 / tempo))
    if len(l) < n:
        l = np.pad(l, (0, n - len(l))); r = np.pad(r, (0, n - len(r)))
    l, r = l[:n], r[:n]
    np.save(cp, np.stack([l, r]).astype(np.float32))
    return Loop(l, r, e["beats"], tempo, name)


_soxr = None


def _has_soxr():
    global _soxr
    if _soxr is None:
        out = subprocess.run(["ffmpeg", "-hide_banner", "-buildconf"], capture_output=True, text=True).stdout
        _soxr = "libsoxr" in out
    return _soxr


# ---------------------------------------------------------------- analysis (a text stand-in for ears)

def chroma(x, lo=60.0, hi=2000.0):
    """12-bin pitch-class energy of a mono segment."""
    n = len(x)
    if n < 2048:
        return np.zeros(12)
    w = np.hanning(n)
    X = np.abs(np.fft.rfft(x * w)) ** 2
    f = np.fft.rfftfreq(n, 1 / SR)
    m = (f >= lo) & (f <= hi)
    pc = (np.round(12 * np.log2(f[m] / 440.0)) + 9) % 12
    c = np.bincount(pc.astype(int), weights=X[m], minlength=12)
    return c / (c.max() + 1e-12)


def chord_name(c, k=4):
    idx = np.argsort(c)[::-1][:k]
    return " ".join(NOTES[i] for i in idx if c[i] > 0.25)


def bass_note(x):
    c = chroma(x, 30.0, 180.0)
    return NOTES[int(np.argmax(c))] if c.max() > 0 else "-"


def f0(x):
    """Rough fundamental of a short voiced segment by autocorrelation (80-1000 Hz), or None."""
    x = x - x.mean()
    if np.sqrt(np.mean(x ** 2)) < 1e-3:
        return None
    n = len(x)
    m = 1 << int(np.ceil(np.log2(2 * n)))
    X = np.fft.rfft(x * np.hanning(n), m)
    ac = np.fft.irfft(np.abs(X) ** 2, m)[:n]
    ac /= ac[0] + 1e-12
    lo, hi = int(SR / 1000), int(SR / 80)
    i = lo + int(np.argmax(ac[lo:hi]))
    if ac[i] < 0.45:
        return None
    return SR / i


def note_of(hz):
    if not hz:
        return "-"
    m = 69 + 12 * np.log2(hz / 440.0)
    return f"{NOTES[int(round(m)) % 12]}{int(round(m)) // 12 - 1}{'+' if m - round(m) > 0.25 else '-' if m - round(m) < -0.25 else ''}"


def onsets(x, hop=256, thresh=1.6):
    """Sample positions of onsets (energy-flux peaks)."""
    e = np.array([np.sum(x[i:i + 1024] ** 2) for i in range(0, len(x) - 1024, hop)])
    e = np.log10(e + 1e-9)
    d = np.diff(e, prepend=e[0])
    d[d < 0] = 0
    out, last = [], -10
    thr = thresh * (np.median(d[d > 0]) if np.any(d > 0) else 1)
    for i in range(1, len(d) - 1):
        if d[i] > thr and d[i] >= d[i - 1] and d[i] >= d[i + 1] and i - last > 8:
            out.append(i * hop)
            last = i
    return out


def describe(lp: Loop, per=4):
    """Per-bar loudness, chord and bass note."""
    rows = []
    m = lp.mono()
    for b in range(0, lp.beats, per):
        seg = m[lp.beat(b):lp.beat(b + per)]
        rms = 20 * np.log10(np.sqrt(np.mean(seg ** 2)) + 1e-9)
        rows.append(f"  bar {b // per + 1:2d}: {rms:6.1f} dB | {chord_name(chroma(seg)):14s} | bass {bass_note(seg)}")
    return "\n".join(rows)


def syllables(lp: Loop):
    """Each onset in a vocal loop: beat position, length to next onset, rms, pitch."""
    m = lp.mono()
    on = onsets(m)
    out = []
    for i, s in enumerate(on):
        e = on[i + 1] if i + 1 < len(on) else len(m)
        seg = m[s:e]
        mid = seg[len(seg) // 5: len(seg) // 5 + 2048] if len(seg) > 2600 else seg
        rms = 20 * np.log10(np.sqrt(np.mean(seg ** 2)) + 1e-9)
        out.append((s / lp.spb, (e - s) / lp.spb, rms, note_of(f0(mid))))
    return out


if __name__ == "__main__":
    tempo = float(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1].replace(".", "").isdigit() else None
    names = sys.argv[2:] if tempo else sys.argv[1:]
    for nm in names:
        lp = load(nm, tempo)
        e = info(nm)
        print(f"## {nm}  ({e['tempo']}->{lp.tempo}, {e['key']} {e['keyType']}, {e['beats']} beats)")
        print(describe(lp))
        if e["category"] == "Vocals" or "Vox" in nm or "Vocal" in nm or "Lyric" in nm:
            for b, ln, rms, nt in syllables(lp):
                if rms > -45:
                    print(f"    syl @{b:6.2f} len {ln:5.2f} {rms:6.1f} dB {nt}")


def clear_cache():
    """Delete the decoded-loop cache (run after each render to keep the disk light)."""
    import shutil
    shutil.rmtree(CACHE, ignore_errors=True)
