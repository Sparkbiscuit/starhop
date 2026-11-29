#!/usr/bin/python3
"""Assembles the launch music (v2) from the Logic Pro bounces: the App Preview cut and the trailer cut.

    /usr/bin/python3 Tools/music/logic/assemble.py            # both cuts
    /usr/bin/python3 Tools/music/logic/assemble.py preview    # one

Reads, from build/music/logic/ (Logic writes them; parts.py writes the MIDI they were made from):
    say-it-slower.wav, cherry-lights.wav    each Logic project bounced whole, from bar 1, 48 kHz
    <song>-stems/*.wav                       File > Export > All Tracks as Audio Files
    midi/layout.json                         where each cut sits on each project's timeline

Each Logic project holds both cuts on one timeline (parts.py), so this script slices them, joins
them with v1's echo out (Tools/music: the half-beat ping-pong, the rising high-pass, the kick
ducking), adds a reverse cymbal from Apple's Transition Effects loops that peaks on the drop, and
masters the joined piece to -14 LUFS integrated and -1 dBTP. Then it measures what can be measured
without ears. Writes to build/music/:
    preview.wav, trailer.wav (48 kHz, 24-bit), preview.m4a, trailer.m4a (AAC 256 kbps)
    <cut>-stems/{drums,bass,keys,lead,echo-fx}.wav, tempo.json, checks.json, pictures
"""
from __future__ import annotations

import glob
import json
import os
import subprocess
import sys
import time

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))   # Tools/music: v1's dsp, measure and timing code

import measure  # noqa: E402
from dsp import SR, Bus, butter_hp, eq, limiter_gain, make_ir, pingpong, reverb, sidechain_env, svf, true_peak_env  # noqa: E402
from render import write_wav  # noqa: E402
from songs import Grid  # noqa: E402

MUSIC = os.environ.get("STARHOP_MUSIC", "/Users/nichris/Desktop/Starhop/build/music")
LOGIC = os.path.join(MUSIC, "logic")
STEMS = ["drums", "bass", "keys", "lead", "echo-fx"]

CUTS = {
    # total seconds. The preview must stay under 30 s (App Store); the trailer rings out to 50 s.
    "preview": {"total": 29.5},
    "trailer": {"total": 50.0},
}
TARGET_LUFS = -14.0
CEILING_DBTP = -1.5      # the safety limiter's ceiling; the AAC encode overshoots ~0.3 dB, the brief's limit is -1.0 dBTP
SIS_UNDER_CL_LU = 2.5    # Say It Slower's groove sits this far under Cherry Lights, so the drop lifts
ECHO_FEEDBACK = 0.55
ECHO_BOOST_DB = 4.0      # the echo against the dry lead, so it carries over the drop
CYMBAL_LOOP = "/Library/Audio/Apple Loops/Apple/19 Transition Effects/Reverse Cymbal Riser 01.caf"
CYMBAL_DB = -9.0

# Logic's exported track files, by the track names parts.py gave them, into the delivered stems.
STEM_OF = {"kick": "drums", "drums": "drums", "perc": "drums", "shaker": "drums", "conga": "drums",
           "tamb": "drums", "topper": "drums", "beat": "drums", "bass": "bass", "keys": "keys",
           "piano": "keys", "pad": "keys", "stabs": "keys", "organ": "keys", "lead": "lead",
           "whistle": "lead", "vox": "lead", "riser": "echo-fx", "fx": "echo-fx", "sweep": "echo-fx",
           "reverb": "echo-fx", "delay": "echo-fx", "aux": "echo-fx", "bus": "echo-fx"}


def db(x):
    return 10 ** (x / 20)


def read_audio(path):
    """Any audio file (WAV of any depth or float, CAF, AIFF) as float64 stereo at 48 kHz."""
    p = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                       capture_output=True, check=True)
    x = np.frombuffer(p.stdout, dtype="<f4").reshape(-1, 2).astype(np.float64)
    return x[:, 0].copy(), x[:, 1].copy()


def take(x, start, n):
    """n samples of x from start, zero-padded."""
    out = np.zeros(n)
    a = max(0, start)
    b = min(len(x), start + n)
    if b > a:
        out[a - start:b - start] = x[a:b]
    return out


class Song:
    """A Logic bounce, its exported tracks, and where each cut sits on its timeline."""

    def __init__(self, name, layout):
        self.name = name
        self.bpm = layout["bpm"]
        self.cuts = layout["cuts"]
        self.grid = Grid(self.bpm)
        self.mix = read_audio(os.path.join(LOGIC, f"{name}.wav"))
        self.tracks = {}
        for path in sorted(glob.glob(os.path.join(LOGIC, f"{name}-stems", "*"))):
            if os.path.splitext(path)[1].lower() not in (".wav", ".aif", ".aiff", ".caf"):
                continue
            self.tracks[os.path.splitext(os.path.basename(path))[0]] = read_audio(path)
        if not self.tracks:
            raise SystemExit(f"no exported tracks in {LOGIC}/{name}-stems")

    def cut_start(self, cut):
        """The sample where the cut's bar 1 sits in the bounce."""
        return int(round(self.grid.t(self.cuts[cut]["bar0"]) * SR))

    def track(self, key):
        """The exported track whose file name contains key (the first match)."""
        for k, v in self.tracks.items():
            if key in k.lower():
                return v
        raise KeyError(f"{self.name}: no exported track named like {key!r} in {list(self.tracks)}")

    def stem_groups(self):
        groups = {s: [] for s in STEMS}
        for k in self.tracks:
            low = k.lower()
            stem = next((v for key, v in STEM_OF.items() if key in low), "echo-fx")
            groups[stem].append(k)
        return groups


def master_gain(mix, tracks, a, b):
    """The gain from the sum of the exported tracks to the bounce over [a, b): what the mix bus adds."""
    s = sum(t[0][a:b] + t[1][a:b] for t in tracks.values())
    m = mix[0][a:b] + mix[1][a:b]
    return float(np.dot(m, s) / (np.dot(s, s) + 1e-12))


def render(cut, sis: Song, cl: Song):
    t0 = time.time()
    total = CUTS[cut]["total"]
    n = int(round(total * SR))
    c1, c2 = sis.cuts[cut], cl.cuts[cut]
    g1 = Grid(sis.bpm)
    bars1 = c1["bars"]
    cut_s = int(round(g1.t(bars1, 3.5) * SR))          # beat 4's "and": the dry song stops dead
    throw_s = int(round(g1.t(bars1, 2.0) * SR))        # beat 3: the lead goes into the delay
    drop_t = g1.t(bars1 + 1)
    drop_s = int(round(drop_t * SR))
    g2 = Grid(cl.bpm, drop_t)
    bars2 = c2["bars"]
    s1, s2 = sis.cut_start(cut), cl.cut_start(cut)

    # ---------------- Say It Slower, stopped dead (a 3 ms fade so it doesn't click)
    gate = np.ones(n)
    f = int(0.003 * SR)
    gate[cut_s:cut_s + f] = np.cos(np.linspace(0, np.pi / 2, f)) ** 2
    gate[cut_s + f:] = 0.0
    song1 = Bus(n)
    song1.l, song1.r = take(sis.mix[0], s1, n) * gate, take(sis.mix[1], s1, n) * gate
    tr1 = {k: Bus(n) for k in STEMS}
    for stem, names in sis.stem_groups().items():
        for k in names:
            tr1[stem].l += take(sis.tracks[k][0], s1, n) * gate
            tr1[stem].r += take(sis.tracks[k][1], s1, n) * gate
    gm1 = master_gain(sis.mix, sis.tracks, s1, s1 + cut_s)

    # ---------------- Cherry Lights, from the drop
    song2 = Bus(n)
    song2.l[drop_s:] = take(cl.mix[0], s2, n - drop_s)
    song2.r[drop_s:] = take(cl.mix[1], s2, n - drop_s)
    tr2 = {k: Bus(n) for k in STEMS}
    for stem, names in cl.stem_groups().items():
        for k in names:
            tr2[stem].l[drop_s:] += take(cl.tracks[k][0], s2, n - drop_s)
            tr2[stem].r[drop_s:] += take(cl.tracks[k][1], s2, n - drop_s)
    end2 = s2 + int(round(bars2 * 4 * 60 / cl.bpm * SR))
    gm2 = master_gain(cl.mix, cl.tracks, s2, end2)

    # ---------------- the balance: Say It Slower's groove under Cherry Lights' full bars
    groove_a = int(round(g1.t(c1["bars"] - 1) * SR))
    l1 = measure.lufs(song1.l[groove_a:cut_s], song1.r[groove_a:cut_s])
    full_b = int(round(g2.t(bars2) * SR))
    l2 = measure.lufs(song2.l[drop_s:full_b], song2.r[drop_s:full_b])
    sis_gain = db((l2 - SIS_UNDER_CL_LU) - l1)

    # ---------------- the echo out: the lead's last phrase, from beat 3, into a half-beat ping-pong
    lead = sis.track("lead")
    ll, lr = take(lead[0], s1, n), take(lead[1], s1, n)
    send = np.zeros(n)
    ramp = int(0.004 * SR)
    send[throw_s:cut_s] = 1.0
    send[throw_s:throw_s + ramp] = np.linspace(0, 1, ramp)
    send[cut_s - f:cut_s] = np.cos(np.linspace(0, np.pi / 2, f)) ** 2
    delay_samples = 30.0 / sis.bpm * SR
    el, er = pingpong(ll * send, lr * send, delay_samples, ECHO_FEEDBACK)
    hp = np.full(n, 200.0)
    tail_end = drop_s + int(2.5 * SR)
    x = np.linspace(0, 1, tail_end - cut_s)
    hp[cut_s:tail_end] = 200 * (1200 / 200) ** x
    hp[tail_end:] = 1200
    el, er = svf(el, hp, 0.1, "hp"), svf(er, hp, 0.1, "hp")
    kicks2 = [int(round(g2.t(1, b) * SR)) for b in range(bars2 * 4)]
    duck = sidechain_env(n, kicks2, depth_db=3.0, attack=0.002, hold=0.01, release=0.15)
    end = np.ones(n)
    a, b = drop_s + int(2.6 * SR), drop_s + int(3.2 * SR)
    end[a:b] = np.cos(np.linspace(0, np.pi / 2, b - a)) ** 2
    end[b:] = 0
    echo = Bus(n)
    eg = gm1 * sis_gain * db(ECHO_BOOST_DB)
    echo.l, echo.r = el * duck * end * eg, er * duck * end * eg
    verb = reverb(echo, make_ir(t60=1.2, predelay=0.01, seed=3, size=0.8))

    # ---------------- the reverse cymbal, peaking on the drop
    cl_, cr_ = read_audio(CYMBAL_LOOP)
    env = np.abs(cl_) + np.abs(cr_)
    sm = np.convolve(env, np.ones(240) / 240, mode="same")
    peak = int(np.argmax(sm))
    # keep at most the echo bar's beats 3 and 4 before the peak, then a short decay after it
    pre = min(peak, drop_s - throw_s)
    post = int(0.35 * SR)
    seg_l = cl_[peak - pre:peak + post].copy()
    seg_r = cr_[peak - pre:peak + post].copy()
    fi = int(0.05 * SR)
    seg_l[:fi] *= np.linspace(0, 1, fi)
    seg_r[:fi] *= np.linspace(0, 1, fi)
    fo = np.cos(np.linspace(0, np.pi / 2, post)) ** 2
    seg_l[pre:] *= fo[:len(seg_l) - pre]
    seg_r[pre:] *= fo[:len(seg_r) - pre]
    cym = Bus(n)
    cym.add(drop_s - pre, (seg_l, seg_r), gain=db(CYMBAL_DB) * gm1 * sis_gain)

    # ---------------- the stems: each exported track scaled as the mix bus scaled it
    stems = {k: Bus(n) for k in STEMS}
    for k in STEMS:
        stems[k].mix(tr1[k], gm1 * sis_gain)
        stems[k].mix(tr2[k], gm2)
    stems["echo-fx"].mix(echo)
    stems["echo-fx"].mix(verb, 0.12)
    stems["echo-fx"].mix(cym)

    mix = Bus(n)
    mix.mix(song1, sis_gain)
    mix.mix(song2)
    mix.mix(echo)
    mix.mix(verb, 0.12)
    mix.mix(cym)
    # a gentle 24 Hz high-pass so nothing below the music reaches the limiter
    hp1, hp2 = butter_hp(24.0, 0.54), butter_hp(24.0, 1.31)
    mix.apply(lambda s: eq(s, hp1, hp2))

    # ---------------- master: gain to -14 LUFS and a true-peak limiter at the ceiling
    gain = 1.0
    ceiling = db(CEILING_DBTP)
    for it in range(10):
        pl, pr = mix.l * gain, mix.r * gain
        gl = limiter_gain(true_peak_env(pl, pr), ceiling, look=144, release_ms=110.0)
        L = measure.lufs(pl * gl, pr * gl)
        err = TARGET_LUFS - L
        if abs(err) < 0.02:
            break
        gain *= db(err)
    master = Bus(n)
    master.l, master.r = mix.l * gain * gl, mix.r * gain * gl
    fo_n = int(0.35 * SR)
    fade = np.ones(n)
    fade[n - fo_n:] = np.cos(np.linspace(0, np.pi / 2, fo_n)) ** 2
    master.gain_curve(fade)
    for k in STEMS:
        stems[k].gain_curve(gain * gl * fade)
    gr = -20 * np.log10(gl)
    dyn = {"makeupDb": round(20 * np.log10(gain), 2), "limiterMaxGrDb": round(float(gr.max()), 2),
           "limiterOver1DbPercent": round(float(100 * np.mean(gr > 1.0)), 2),
           "sisGainDb": round(20 * np.log10(sis_gain), 2), "mixBusGainSis": round(gm1, 3),
           "mixBusGainCl": round(gm2, 3)}
    print(f"[{cut}] assembled in {time.time() - t0:.1f} s: {dyn}")

    # ---------------- write
    write_wav(os.path.join(MUSIC, f"{cut}.wav"), master.l, master.r, 24, np.random.default_rng(5))
    sd = os.path.join(MUSIC, f"{cut}-stems")
    os.makedirs(sd, exist_ok=True)
    for k in STEMS:
        write_wav(os.path.join(sd, f"{k}.wav"), stems[k].l, stems[k].r, 24, None)

    # ---------------- tempo map
    bars = []
    for b in range(1, bars1 + 1):
        t = g1.t(b)
        bars.append({"bar": b, "song": "Say It Slower", "songBar": b, "bpm": sis.bpm,
                     "start": round(t, 6), "sample": int(round(t * SR)), "frame30": int(round(t * 30))})
    for b in range(1, bars2 + 1):
        t = g2.t(b)
        bars.append({"bar": bars1 + b, "song": "Cherry Lights", "songBar": b, "bpm": cl.bpm,
                     "start": round(t, 6), "sample": int(round(t * SR)), "frame30": int(round(t * 30))})
    tempo = {
        "length": round(n / SR, 6), "samples": n, "sampleRate": SR, "bars": bars,
        "drop": {"bar": bars1 + 1, "time": round(drop_t, 6), "sample": drop_s, "frame30": int(round(drop_t * 30))},
        "echo": {
            "throw": {"time": round(throw_s / SR, 6), "sample": throw_s,
                      "note": f"bar {bars1} beat 3: the lead goes into the delay"},
            "stop": {"time": round(cut_s / SR, 6), "sample": cut_s,
                     "note": f"bar {bars1} beat 4's and: the dry song stops"},
            "delaySeconds": round(delay_samples / SR, 6), "feedback": ECHO_FEEDBACK,
        },
        "accents": [{"bar": bars1 + b, "songBar": b, "time": round(g2.t(b), 6),
                     "what": "crash and stab" if b == 1 else "stab, after a small fill"}
                    for b in [1] + c2["accents"]],
        "end": {"bar": bars1 + bars2, "time": round(g2.t(bars2), 6), "note": "one stab, then the ringing E flat chord"},
        "ringOutFrom": round(g2.t(bars2 + 1), 6),
    }
    info = {"n": n, "cut_s": cut_s, "drop_s": drop_s, "g1": g1, "g2": g2, "bars1": bars1, "bars2": bars2,
            "s1": s1, "s2": s2, "delay": delay_samples}
    return tempo, info, dyn


# ======================================================================== checks

THIRD_OCTAVES = [25, 31.5, 40, 50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630, 800, 1000, 1250,
                 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000, 10000, 12500, 16000]
# A typical modern house master's long-term balance in third-octave bands, dB against the 1 kHz band.
# An approximation (no reference track was measured): close to pink noise through the mids, a broad
# lift of about 10 dB around 50 to 100 Hz for the kick and sub, and a roll-off above 5 kHz.
HOUSE_REF = [2, 6, 9, 11, 12, 12, 11, 9, 7, 5.5, 4, 3, 2, 1.5, 1, 0.5, 0, -0.5, -1, -1.5, -2.5, -3, -4, -5,
             -6, -7.5, -9, -11, -14]


def third_octave_levels(l, r):
    m = 0.5 * (l + r)
    seg = 1 << 15
    win = np.hanning(seg)
    acc = None
    count = 0
    for a in range(0, len(m) - seg, seg // 2):
        X = np.abs(np.fft.rfft(m[a:a + seg] * win)) ** 2
        acc = X if acc is None else acc + X
        count += 1
    f = np.fft.rfftfreq(seg, 1 / SR)
    out = []
    for fc in THIRD_OCTAVES:
        lo, hi = fc / 2 ** (1 / 6), fc * 2 ** (1 / 6)
        out.append(10 * np.log10(acc[(f >= lo) & (f < hi)].sum() / count + 1e-20))
    out = np.array(out)
    return out - out[THIRD_OCTAVES.index(1000)]


def kick_offsets(kick, starts, search_ms=6.0):
    """Where each kick lands against its scheduled sample: the onset is the first sample within the
    search window whose level reaches 30% of that hit's peak (a kick's attack is a few samples)."""
    w = int(search_ms / 1000 * SR)
    out = []
    for s in starts:
        a = max(0, s - w)
        seg = np.abs(kick[a:s + w + int(0.03 * SR)])
        if seg.max() < 1e-4:
            out.append(None)
            continue
        on = int(np.argmax(seg >= 0.3 * seg.max()))
        out.append(a + on - s)
    return out


def checks(cut, tempo, info, sis, cl):
    path = os.path.join(MUSIC, f"{cut}.wav")
    l, r, _, _ = measure.read_wav(path)
    res = {}
    res["integrated"] = round(measure.lufs(l, r), 2)
    res["truePeak"] = round(measure.true_peak_db(l, r), 2)
    res["samplePeak"] = round(20 * np.log10(max(np.abs(l).max(), np.abs(r).max())), 2)
    res["lra"] = round(measure.lra(l, r), 1)
    res["dc"] = [float(f"{l.mean():.2e}"), float(f"{r.mean():.2e}")]
    res["fullScaleSamples"] = int(np.sum(np.abs(l) > 0.999) + np.sum(np.abs(r) > 0.999))
    drop = info["drop_s"]
    end_s = int(tempo["end"]["time"] * SR)
    ts, st = measure.short_term(l, r)
    res["shortTermMaxSayItSlower"] = round(float(np.max(st[(ts > 4) & (ts < drop / SR)])), 1)
    res["shortTermMaxCherryLights"] = round(float(np.max(st[(ts > drop / SR + 3) & (ts < end_s / SR)])), 1)
    res["sectionLufsSayItSlower"] = round(measure.lufs(l[:drop], r[:drop]), 1)
    res["sectionLufsCherryLights"] = round(measure.lufs(l[drop:end_s], r[drop:end_s]), 1)
    res["lrCorrelation"] = round(float(np.corrcoef(l, r)[0, 1]), 2)
    mono = 0.5 * (l + r)
    res["monoFoldDownLu"] = round(measure.lufs(mono, mono) - res["integrated"], 2)
    lows = svf(svf(mono, 120, 0, "lp"), 120, 0, "lp")
    side = 0.5 * (l - r)
    side_lo = svf(svf(side, 120, 0, "lp"), 120, 0, "lp")
    res["sideUnder120HzDb"] = round(10 * np.log10((side_lo ** 2).mean() / ((lows ** 2).mean() + 1e-20) + 1e-20), 1)
    # kicks on the grid, from each song's exported kick track
    n = info["n"]
    g1, g2 = info["g1"], info["g2"]
    k1 = sis.track("kick")
    k1 = take(k1[0] + k1[1], info["s1"], n)
    k2 = cl.track("kick")
    k2m = np.zeros(n)
    k2m[drop:] = take(k2[0] + k2[1], info["s2"], n - drop)
    # every kick the MIDI scheduled (parts.py), in samples of this cut
    beats1 = [int(round(g1.t(1, b) * SR)) for b in sis.cuts[cut]["kickBeats"]]
    beats2 = [int(round(g2.t(1, b) * SR)) for b in cl.cuts[cut]["kickBeats"]]
    res["kickOffGridBeats"] = sum(1 for b in sis.cuts[cut]["kickBeats"] + cl.cuts[cut]["kickBeats"]
                                  if abs(b * 4 - round(b * 4)) > 1e-6)
    off1 = [o for o in kick_offsets(k1, beats1) if o is not None]
    off2 = [o for o in kick_offsets(k2m, beats2) if o is not None]
    offs = np.array(off1 + off2)
    res["kicksFound"] = len(offs)
    res["kickOffsetSamplesMedian"] = int(np.median(offs)) if len(offs) else None
    res["kickOffsetSamplesMax"] = int(np.abs(offs).max()) if len(offs) else None
    res["kickOffsetMsMax"] = round(float(np.abs(offs).max() / SR * 1000), 2) if len(offs) else None
    res["kicksOffGridOver1ms"] = int(np.sum(np.abs(offs) > SR / 1000))
    # click at the hard stop
    res["stopStepDb"] = round(measure.clicks_at(l, r, info["cut_s"]), 1)
    res["echoDelaySeconds"] = round(info["delay"] / SR, 6)
    res["barCount"] = len(tempo["bars"])
    # spectral balance against a typical house master (third octaves, against 1 kHz)
    lv = third_octave_levels(l[drop:end_s], r[drop:end_s])
    diff = lv - np.array(HOUSE_REF)
    res["spectrumCherryLightsVsHouseRef"] = {str(f): round(float(d), 1) for f, d in zip(THIRD_OCTAVES, diff)}
    lv1 = third_octave_levels(l[:drop], r[:drop])
    diff1 = lv1 - np.array(HOUSE_REF)
    res["spectrumSayItSlowerVsHouseRef"] = {str(f): round(float(d), 1) for f, d in zip(THIRD_OCTAVES, diff1)}
    idx = [i for i, f in enumerate(THIRD_OCTAVES) if 100 <= f <= 10000]
    lf = np.log2(np.array(THIRD_OCTAVES)[idx])
    res["tiltDbPerOctave100to10k"] = {"cherryLights": round(float(np.polyfit(lf, lv[idx], 1)[0]), 2),
                                      "sayItSlower": round(float(np.polyfit(lf, lv1[idx], 1)[0]), 2),
                                      "houseRef": round(float(np.polyfit(lf, np.array(HOUSE_REF)[idx], 1)[0]), 2)}
    return res


def pictures(cut, tempo):
    wav = os.path.join(MUSIC, f"{cut}.wav")
    drop = tempo["drop"]["time"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-lavfi",
                    "showspectrumpic=s=1600x700:mode=combined:scale=log:fscale=log:legend=1:color=intensity",
                    os.path.join(MUSIC, f"{cut}-spectrogram.png")], check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{drop - 2.6:.3f}", "-t", "5.2", "-i", wav, "-lavfi",
                    "showspectrumpic=s=1200x600:mode=combined:scale=log:fscale=log:legend=1:color=intensity",
                    os.path.join(MUSIC, f"{cut}-transition.png")], check=True)


def phone(cut):
    wav = os.path.join(MUSIC, f"{cut}.wav")
    subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "256000", "-q", "127", wav,
                    os.path.join(MUSIC, f"{cut}.m4a")], check=True)


def ffmpeg_loudness(path):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=peak=true",
                        "-f", "null", "-"], capture_output=True, text=True)
    out = {}
    for ln in p.stderr.splitlines():
        s = ln.strip()
        if s.startswith("I:") and "LUFS" in s:
            out["I"] = float(s.split()[1])
        if s.startswith("Peak:") and "dBFS" in s:
            out["TP"] = float(s.split()[1])
        if s.startswith("LRA:") and "LU" in s:
            out["LRA"] = float(s.split()[1])
    return out


def main():
    cuts = sys.argv[1:] or ["preview", "trailer"]
    layout = json.load(open(os.path.join(LOGIC, "midi", "layout.json")))
    sis = Song("say-it-slower", layout["say-it-slower"])
    cl = Song("cherry-lights", layout["cherry-lights"])
    print("tracks:", {s.name: list(s.tracks) for s in (sis, cl)})
    tp_path = os.path.join(MUSIC, "tempo.json")
    ck_path = os.path.join(MUSIC, "checks.json")
    tempo_all = json.load(open(tp_path)) if os.path.exists(tp_path) else {}
    report = json.load(open(ck_path)) if os.path.exists(ck_path) else {}
    for cut in cuts:
        tempo, info, dyn = render(cut, sis, cl)
        tempo_all[cut] = tempo
        res = checks(cut, tempo, info, sis, cl)
        res.update(dyn)
        pictures(cut, tempo)
        phone(cut)
        res["ffmpegWav"] = ffmpeg_loudness(os.path.join(MUSIC, f"{cut}.wav"))
        res["ffmpegM4a"] = ffmpeg_loudness(os.path.join(MUSIC, f"{cut}.m4a"))
        report[cut] = res
        print(json.dumps({cut: {k: v for k, v in res.items() if not k.startswith("spectrum")}}, indent=1))
    tempo_all["about"] = (f"Music v2 (Logic Pro). Say It Slower at {sis.bpm} BPM, Cherry Lights at {cl.bpm} BPM. "
                          "Bar start times in seconds from the first sample; sample is at 48 kHz; frame30 is the "
                          "nearest frame at 30 fps.")
    tempo_all["tempos"] = {"Say It Slower": sis.bpm, "Cherry Lights": cl.bpm}
    json.dump(tempo_all, open(tp_path, "w"), indent=1)
    json.dump(report, open(ck_path, "w"), indent=1)


if __name__ == "__main__":
    main()
