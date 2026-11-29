"""Arrange loops on a bar grid, mix them like a record, master gently, and measure the result.

A Song holds named tracks (stereo Buses). Each track has a channel: high-pass, EQ, saturation,
compression, mono lows, sidechain from the kick, and reverb and delay sends. The master gets glue
compression, mono below 120 Hz, then gain to the loudness target and a true-peak limiter that is
only meant to catch peaks (its gain reduction is reported, to keep the crest factor honest).

The measurements stand in for ears: long-term spectral slope, 100-300 Hz against 2-6 kHz, the width
of the lows, crest factor, and loudness per section.
"""
from __future__ import annotations

import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import measure  # noqa: E402
from dsp import (SR, Bus, butter_hp, comp_gain, eq, limiter_gain, make_ir, peaking, pingpong,  # noqa: E402
                 reverb, shelf, sidechain_env, svf, true_peak_env)

from loops import Loop  # noqa: E402


def db(x):
    return 10 ** (x / 20)


class Channel:
    def __init__(self, hp=30.0, lp=None, eqs=(), sat=0.0, comp=None, mono_below=120.0, duck=0.0,
                 duck_release=0.18, rev=0.0, dly=0.0, gain=0.0, width=1.0, pan=0.0):
        self.hp, self.lp, self.eqs, self.sat, self.comp = hp, lp, eqs, sat, comp
        self.mono_below, self.duck, self.duck_release = mono_below, duck, duck_release
        self.rev, self.dly, self.gain, self.width, self.pan = rev, dly, gain, width, pan


class Song:
    def __init__(self, tempo, bars, tail_beats=4):
        self.tempo = tempo
        self.bars = bars
        self.spb = SR * 60.0 / tempo
        self.n = int(round((bars * 4 + tail_beats) * self.spb))
        self.end = int(round(bars * 4 * self.spb))
        self.tracks: dict[str, Bus] = {}
        self.ch: dict[str, Channel] = {}
        self.kicks: list[int] = []
        self.autos: dict[str, list] = {}
        self.sections: list[tuple[str, int]] = []

    # ------------------------------------------------ placement
    def at(self, bar, beat=0.0):
        """Sample position of bar (1-based) plus beats."""
        return int(round(((bar - 1) * 4 + beat) * self.spb))

    def track(self, name, ch: Channel | None = None):
        if name not in self.tracks:
            self.tracks[name] = Bus(self.n)
            self.ch[name] = ch or Channel()
        elif ch is not None:
            self.ch[name] = ch
        return self.tracks[name]

    def place(self, name, lp: Loop, bar, beats=None, src_beat=0.0, gain_db=0.0, fade_in=0.0, fade_out=0.004,
              beat=0.0, xfade=0.003, reverse=False, pitch_env=None):
        """Tile `lp` from src_beat for `beats` beats starting at bar/beat. Fades in seconds."""
        beats = lp.beats - src_beat if beats is None else beats
        start = self.at(bar, beat)
        total = int(round(beats * lp.spb))
        pos, out_l, out_r = 0, np.zeros(total), np.zeros(total)
        sb = lp.beat(src_beat)
        L = len(lp.l)
        while pos < total:
            a = (sb + pos) % L
            take = min(total - pos, L - a)
            out_l[pos:pos + take] = lp.l[a:a + take]
            out_r[pos:pos + take] = lp.r[a:a + take]
            pos += take
        if reverse:
            out_l, out_r = out_l[::-1].copy(), out_r[::-1].copy()
        fi = max(int(fade_in * SR), int(xfade * SR))
        fo = max(int(fade_out * SR), int(xfade * SR))
        if fi and fi < total:
            ramp = np.linspace(0, 1, fi)
            out_l[:fi] *= ramp; out_r[:fi] *= ramp
        if fo and fo < total:
            ramp = np.linspace(1, 0, fo)
            out_l[-fo:] *= ramp; out_r[-fo:] *= ramp
        self.track(name).add(start, (out_l, out_r), gain=db(gain_db))

    def hit(self, name, sig, bar, beat=0.0, gain_db=0.0):
        """A one-shot (mono array or (l, r))."""
        if not isinstance(sig, tuple):
            sig = (sig, sig)
        self.track(name).add(self.at(bar, beat), sig, gain=db(gain_db))

    def kick_grid(self, bar0, bar1, beats=(0, 1, 2, 3)):
        for b in range(bar0, bar1):
            for bt in beats:
                self.kicks.append(self.at(b, bt))

    def automate(self, name, kind, bar0, bar1, v0, v1, curve=1.0):
        """kind: 'lp' or 'hp' cutoff sweep (Hz, log), or 'gain' (dB, linear in dB)."""
        self.autos.setdefault(name, []).append((kind, self.at(bar0), self.at(bar1), v0, v1, curve))

    def section(self, label, bar):
        self.sections.append((label, self.at(bar)))

    # ------------------------------------------------ mixing
    def _channel(self, name, bus: Bus, kicks_env):
        c = self.ch[name]
        l, r = bus.l.copy(), bus.r.copy()
        if not np.any(l) and not np.any(r):
            return l, r
        stages = []
        if c.hp:
            stages.append(butter_hp(c.hp))
            stages.append(butter_hp(c.hp))
        for e in c.eqs:
            kind = e[0]
            if kind == "peak":
                stages.append(peaking(e[1], e[2], e[3] if len(e) > 3 else 1.0))
            elif kind == "low":
                stages.append(shelf(e[1], e[2], high=False))
            elif kind == "high":
                stages.append(shelf(e[1], e[2], high=True))
        if stages:
            l, r = eq(l, *stages), eq(r, *stages)
        if c.lp:
            l, r = svf(l, c.lp, 0.0, "lp"), svf(r, c.lp, 0.0, "lp")
        for kind, a, z, v0, v1, curve in self.autos.get(name, []):
            seg = slice(a, z)
            t = np.linspace(0, 1, z - a) ** curve
            if kind in ("lp", "hp"):
                fc = np.exp(np.log(v0) + (np.log(v1) - np.log(v0)) * t)
                pad = int(0.05 * SR)
                a2 = max(0, a - pad)
                fcs = np.concatenate([np.full(a - a2, v0), fc])
                for arr in (l, r):
                    arr[a2:z] = svf(arr[a2:z], fcs, 0.1, kind)
                # hold the end value afterwards only if it closes the filter
            else:
                g = db(v0 + (v1 - v0) * t)
                l[seg] *= g; r[seg] *= g
        if c.sat:
            # gentle tape-style saturation, level-matched
            pre = np.sqrt(np.mean(l ** 2 + r ** 2)) + 1e-12
            l, r = np.tanh(l * (1 + 3 * c.sat)) / (1 + 3 * c.sat), np.tanh(r * (1 + 3 * c.sat)) / (1 + 3 * c.sat)
            post = np.sqrt(np.mean(l ** 2 + r ** 2)) + 1e-12
            l, r = l * pre / post, r * pre / post
        if c.comp:
            th, ratio, att, rel = c.comp
            g = comp_gain(np.maximum(np.abs(l), np.abs(r)), th, ratio, 6.0, att, rel)
            l, r = l * g, r * g
        if c.width != 1.0 or c.pan:
            m, s = 0.5 * (l + r), 0.5 * (l - r) * c.width
            l, r = m + s, m - s
            if c.pan:
                th = (c.pan + 1) * np.pi / 4
                l, r = l * np.cos(th) * np.sqrt(2), r * np.sin(th) * np.sqrt(2)
        if c.mono_below:
            m, s = 0.5 * (l + r), 0.5 * (l - r)
            s = eq(s, butter_hp(c.mono_below), butter_hp(c.mono_below))
            l, r = m + s, m - s
        if c.duck and kicks_env is not None:
            env = kicks_env[c.duck_release]
            g = db(-c.duck * (1 - env))
            l, r = l * g, r * g
        g = db(c.gain)
        return l * g, r * g

    def mix(self, master_db=-14.0, ceiling_dbtp=-1.5, glue=(-3.0, 2.0, 30.0, 200.0), rev_t60=2.2,
            dly_beats=0.75, master_eq=(), sat=0.0, fixed_gain_db=None):
        envs = None
        if self.kicks:
            # unit ducking envelopes (0 at the hit, 1 at rest) for a few release times
            envs = {}
            for rel in {c.duck_release for c in self.ch.values() if c.duck}:
                raw = sidechain_env(self.n, self.kicks, depth_db=60.0, attack=0.001, hold=0.004, release=rel, curve=1.6)
                envs[rel] = np.clip((20 * np.log10(raw + 1e-9) + 60) / 60, 0, 1)
        out = Bus(self.n)
        rev_in, dly_in = Bus(self.n), Bus(self.n)
        self.stems = {}
        for name, bus in self.tracks.items():
            l, r = self._channel(name, bus, envs)
            self.stems[name] = (l, r)
            out.l += l; out.r += r
            c = self.ch[name]
            if c.rev:
                rev_in.l += l * c.rev; rev_in.r += r * c.rev
            if c.dly:
                dly_in.l += l * c.dly; dly_in.r += r * c.dly
        if np.any(rev_in.l):
            wet = reverb(rev_in, make_ir(t60=rev_t60, predelay=0.025, seed=7), hp=300.0)
            wet.l, wet.r = svf(wet.l, 9000, 0, "lp"), svf(wet.r, 9000, 0, "lp")
            out.l += wet.l; out.r += wet.r
            self.stems["_reverb"] = (wet.l, wet.r)
        if np.any(dly_in.l):
            d = int(round(dly_beats * self.spb))
            dl, dr = pingpong(eq(dly_in.l, butter_hp(400)), eq(dly_in.r, butter_hp(400)), d, 0.38, lp=0.35)
            out.l += dl; out.r += dr
            self.stems["_delay"] = (dl, dr)
        l, r = out.l, out.r
        st = []
        if master_eq:
            for e in master_eq:
                st.append(peaking(e[1], e[2], e[3]) if e[0] == "peak" else shelf(e[1], e[2], high=(e[0] == "high")))
            l, r = eq(l, *st), eq(r, *st)
        # mono below 120 Hz on the master too
        m, s = 0.5 * (l + r), 0.5 * (l - r)
        s = eq(s, butter_hp(120), butter_hp(120))
        l, r = m + s, m - s
        # glue: slow 2:1 on the summed level
        # glue: slow 2:1 on the mid; the threshold is relative to the loudest 4-bar stretch's RMS
        th, ratio, att, rel = glue
        mid = 0.5 * (l + r)
        w = int(16 * self.spb)
        loud = max(np.sqrt(np.mean(mid[a:a + w] ** 2)) for a in range(0, max(1, len(mid) - w), w // 2))
        gg = comp_gain(mid, 20 * np.log10(loud + 1e-12) + th, ratio, 8.0, att, rel)
        self.glue_gr = float(-20 * np.log10(np.min(gg) + 1e-12))
        l, r = l * gg, r * gg
        if sat:
            l, r = np.tanh(l * (1 + sat)) / (1 + sat), np.tanh(r * (1 + sat)) / (1 + sat)
        l, r = l[:self.n], r[:self.n]
        # loudness to target, then a peak catcher; the limiter costs a little loudness, so iterate
        gain_db = master_db - measure.lufs(l[:self.end], r[:self.end]) if fixed_gain_db is None else fixed_gain_db
        for _ in range(4 if fixed_gain_db is None else 1):     # a fixed gain matches another render's master
            l1, r1 = l * db(gain_db), r * db(gain_db)
            gl = limiter_gain(true_peak_env(l1, r1), db(ceiling_dbtp), look=144, release_ms=80.0)
            l2, r2 = l1 * gl, r1 * gl
            err = master_db - measure.lufs(l2[:self.end], r2[:self.end])
            if abs(err) < 0.08 or fixed_gain_db is not None:
                break
            gain_db += err
        self.gain_db = gain_db
        self.limiter_gr = float(-20 * np.log10(np.min(gl) + 1e-12))
        self.limiter_over1 = float(100 * np.mean(gl < db(-1)))
        # fade the tail
        fo = int(0.25 * SR)
        l2[-fo:] *= np.linspace(1, 0, fo); r2[-fo:] *= np.linspace(1, 0, fo)
        self.l, self.r = l2, r2
        # the master chain is linear filters times per-sample gains, so stems can follow it exactly
        self._mst = {"stages": st, "gg": gg, "g": db(gain_db) * gl, "fo": fo, "sat": sat}
        return l2, r2

    def master_stem(self, l, r):
        """A stem (or group sum) through the same master chain, so the stems sum to the master."""
        m = self._mst
        if m["sat"]:
            raise ValueError("stems don't sum through master saturation")
        if m["stages"]:
            l, r = eq(l, *m["stages"]), eq(r, *m["stages"])
        mid, side = 0.5 * (l + r), 0.5 * (l - r)
        side = eq(side, butter_hp(120), butter_hp(120))
        l, r = (mid + side) * m["gg"], (mid - side) * m["gg"]
        l, r = l[:self.n] * m["g"], r[:self.n] * m["g"]
        fo = m["fo"]
        l[-fo:] *= np.linspace(1, 0, fo); r[-fo:] *= np.linspace(1, 0, fo)
        if self.crop_at:
            l, r = self._fade_in(l[self.crop_at:]), self._fade_in(r[self.crop_at:])
        return l, r

    crop_at = 0

    def _fade_in(self, x):
        fi = int(0.002 * SR)
        x = x.copy()
        x[:fi] *= np.linspace(0, 1, fi)
        return x

    def crop(self, bar, beat=0.0):
        """An edit of the finished master: start at bar/beat with a 2 ms entry (no slow fade). Stems follow."""
        self.crop_at = self.at(bar, beat)
        self.l, self.r = self._fade_in(self.l[self.crop_at:]), self._fade_in(self.r[self.crop_at:])

    def write_stems(self, folder, groups):
        """groups: {stem name: [track names]}. Writes 24-bit WAVs and checks they sum to the master."""
        os.makedirs(folder, exist_ok=True)
        used = set()
        sl, sr = np.zeros(len(self.l)), np.zeros(len(self.l))
        for gname, names in groups.items():
            names = [k for k in names if k in self.stems]
            if not names:
                continue
            used.update(names)
            l = sum(self.stems[k][0] for k in names)
            r = sum(self.stems[k][1] for k in names)
            l, r = self.master_stem(l, r)
            sl += l; sr += r
            a = np.stack([l, r], axis=1).astype("<f4")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                            "-c:a", "pcm_s24le", os.path.join(folder, f"{gname}.wav")], input=a.tobytes(), check=True)
        missing = set(self.stems) - used
        if missing:
            raise ValueError(f"tracks in no stem: {sorted(missing)}")
        err = np.max(np.abs(np.concatenate([sl - self.l, sr - self.r])))
        return 20 * np.log10(err + 1e-20)

    # ------------------------------------------------ output
    def write(self, path_m4a, scratch_dir):
        os.makedirs(os.path.dirname(path_m4a), exist_ok=True)
        os.makedirs(scratch_dir, exist_ok=True)
        wav = os.path.join(scratch_dir, os.path.basename(path_m4a).replace(".m4a", ".wav"))
        a = np.stack([self.l, self.r], axis=1).astype("<f4")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                        "-c:a", "pcm_s24le", wav], input=a.tobytes(), check=True)
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "256000", "-q", "127", wav, path_m4a],
                       check=True)
        return wav


# ---------------------------------------------------------------- measurement

def psd_bands(l, r, lo=40.0, hi=16000.0, per_oct=3):
    """Mean power spectral density (dB) in log-spaced bands: pink noise slopes -3 dB/oct here."""
    m = 0.5 * (l + r)
    seg = 1 << 14
    win = np.hanning(seg)
    acc, cnt = None, 0
    for a in range(0, len(m) - seg, seg // 2):
        X = np.abs(np.fft.rfft(m[a:a + seg] * win)) ** 2
        acc = X if acc is None else acc + X
        cnt += 1
    acc /= max(cnt, 1)
    f = np.fft.rfftfreq(seg, 1 / SR)
    nb = int(np.log2(hi / lo) * per_oct) + 1
    fc = lo * 2 ** (np.arange(nb) / per_oct)
    out = []
    for c in fc:
        k = (f >= c * 2 ** (-0.5 / per_oct)) & (f < c * 2 ** (0.5 / per_oct))
        out.append(10 * np.log10(np.mean(acc[k]) + 1e-20))
    return fc, np.array(out)


def band_energy(l, r, f0, f1):
    m = 0.5 * (l + r)
    X = np.abs(np.fft.rfft(m)) ** 2
    f = np.fft.rfftfreq(len(m), 1 / SR)
    return 10 * np.log10(np.sum(X[(f >= f0) & (f < f1)]) + 1e-20)


def low_width(l, r, fc=120.0):
    """Side-to-mid energy below fc, dB (very negative = mono lows)."""
    m, s = 0.5 * (l + r), 0.5 * (l - r)
    M, S = np.abs(np.fft.rfft(m)) ** 2, np.abs(np.fft.rfft(s)) ** 2
    f = np.fft.rfftfreq(len(m), 1 / SR)
    k = f < fc
    return 10 * np.log10((S[k].sum() + 1e-20) / (M[k].sum() + 1e-20))


def report(song: Song, l=None, r=None):
    l = song.l if l is None else l
    r = song.r if r is None else r
    body = slice(0, song.end)
    L, R = l[body], r[body]
    I = measure.lufs(L, R)
    tp = measure.true_peak_db(L, R)
    ts, st = measure.short_term(L, R)
    fc, p = psd_bands(L, R)
    k = (fc >= 100) & (fc <= 10000)
    tilt = np.polyfit(np.log2(fc[k]), p[k], 1)[0]
    lowmid = band_energy(L, R, 100, 300)
    harsh = band_energy(L, R, 2000, 6000)
    sub = band_energy(L, R, 30, 100)
    out = {
        "I": round(I, 2), "TP": round(tp, 2), "PLR": round(tp - I, 1),
        "maxShortTerm": round(float(np.max(st)), 1),
        "tiltPsdDbPerOct": round(float(tilt), 2),
        "lowmid_minus_2to6k": round(lowmid - harsh, 1),
        "sub_minus_lowmid": round(sub - lowmid, 1),
        "lowSideToMidDb": round(low_width(L, R), 1),
        "wideSideToMidDb": round(10 * np.log10(np.sum((0.5 * (L - R)) ** 2) / np.sum((0.5 * (L + R)) ** 2)), 1),
        "limiterMaxGrDb": round(song.limiter_gr, 2), "limiterOver1dBPct": round(song.limiter_over1, 2),
        "glueMaxGrDb": round(song.glue_gr, 2),
    }
    out["b150_500_minus_2to6k"] = round(band_energy(L, R, 150, 500) - harsh, 1)
    out["b150_500_minus_30to120"] = round(band_energy(L, R, 150, 500) - band_energy(L, R, 30, 120), 1)
    # a phone-speaker stand-in: nothing below ~300 Hz survives; how loud is the bass still?
    phone = lambda x: eq(x, butter_hp(300), butter_hp(300), butter_hp(300), butter_hp(300))  # noqa: E731
    bass_names = [k for k in song.stems if k in ("bass", "sub", "808", "midbass", "reese", "pbass")]
    if bass_names:
        a, z = song.sections[-2][1] if len(song.sections) > 1 else 0, song.end
        for lab, pos in song.sections:
            if lab == "drop":
                a = pos
        bl = sum(song.stems[k][0][a:z] for k in bass_names)
        br = sum(song.stems[k][1][a:z] for k in bass_names)
        ml, mr = l[a:z], r[a:z]
        pb = 10 * np.log10(np.mean(phone(bl) ** 2 + phone(br) ** 2) + 1e-20)
        pm = 10 * np.log10(np.mean(phone(ml) ** 2 + phone(mr) ** 2) + 1e-20)
        fb = 10 * np.log10(np.mean(bl ** 2 + br ** 2) + 1e-20)
        out["dropBassOnPhoneVsMixOnPhoneDb"] = round(pb - pm, 1)
        out["dropBassHarmonicsDb"] = round(pb - fb, 1)
    secs = []
    marks = song.sections + [("end", song.end)]
    for (lab, a), (_, z) in zip(marks[:-1], marks[1:]):
        if z - a > SR * 3:
            secs.append(f"{lab}@{a / SR:.1f}s {measure.lufs(l[a:z], r[a:z]):.1f}")
    out["sections"] = secs
    return out


def stem_table(song: Song, a_bar, z_bar):
    a, z = song.at(a_bar), song.at(z_bar)
    rows = []
    for name, (l, r) in song.stems.items():
        seg_l, seg_r = l[a:z], r[a:z]
        rms = 10 * np.log10(np.mean(0.5 * (seg_l ** 2 + seg_r ** 2)) + 1e-20)
        if rms > -80:
            rows.append((rms, name))
    return " | ".join(f"{n} {v:.1f}" for v, n in sorted(rows, reverse=True))
