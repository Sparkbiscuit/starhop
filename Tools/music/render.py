#!/usr/bin/python3
"""Renders the launch video's music: the App Preview cut and the trailer cut.

    /usr/bin/python3 Tools/music/render.py            # both cuts
    /usr/bin/python3 Tools/music/render.py preview    # one

Needs numpy (the system Python 3.9 at /usr/bin/python3 has it) and cc. Writes to build/music/:
    preview.wav, trailer.wav                48 kHz, 24-bit, stereo, mastered to -14 LUFS, -1 dBTP
    <cut>-stems/{drums,bass,keys,lead,echo-fx}.wav   they sum to the master
    tempo.json                              every bar's start and the drop
    preview.m4a, trailer.m4a, trailer-30s.m4a      for a phone
    <cut>-spectrogram.png, <cut>-transition.png, <cut>-waveform.png
The spec is docs/marketing/store/video.md ("The music brief" and the two beat maps).
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import wave

import numpy as np

import instruments as ins
import measure
from dsp import (BUILD, SR, Bus, butter_hp, comp_gain, eq, limiter_gain, make_ir, reverb, shelf,
                 sidechain_env, soft_clip, svf, true_peak_env)
from songs import CL_BPM, SIS_BPM, STEMS, cherry_lights, say_it_slower

CUTS = {
    # total seconds: the preview's last frame is 29.300 s (frame 879 at 30 fps); the trailer rings
    # out to about 50 s.
    "preview": {"total": 29.3, "seed": 112124},
    "trailer": {"total": 50.0, "seed": 124112},
}
TARGET_LUFS = -14.0
CEILING_DBTP = -1.3     # the limiter's ceiling; the brief's limit is -1.0 dBTP

# Stem balance per song (linear gains), set from measured stem loudness.
def db(x):
    return 10 ** (x / 20)


SIS_GAIN = {"drums": db(0.5), "bass": db(1.5), "keys": db(-0.5), "lead": db(0.0), "echo-fx": 1.0}
CL_GAIN = {"drums": db(-2.0), "bass": db(1.0), "keys": db(7.0), "lead": db(8.5), "echo-fx": 1.0}
SIS_LEVEL = db(-3.4)    # Say It Slower against Cherry Lights: the drop should lift
ECHO_BOOST = db(6.0)    # the echo's first repeat against the dry lead, so it carries over the drop
REVERSE_CYMBAL = 0.6


def write_wav(path, l, r, bits=24, rng=None):
    x = np.stack([l, r], axis=1)
    if bits == 24:
        if rng is not None:  # TPDF dither, one LSB
            x = x + (rng.random(x.shape) - rng.random(x.shape)) / (1 << 23)
        q = np.clip(np.round(x * ((1 << 23) - 1)), -(1 << 23), (1 << 23) - 1).astype("<i4")
        raw = q.view(np.uint8).reshape(-1, 4)[:, :3].tobytes()
        sw = 3
    else:
        q = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
        raw = q.tobytes()
        sw = 2
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(sw)
        w.setframerate(SR)
        w.writeframes(raw)


def render(cut, out_dir):
    t0 = time.time()
    cfg = CUTS[cut]
    n = int(round(cfg["total"] * SR))
    rng = np.random.default_rng(cfg["seed"])

    sis, si = say_it_slower(cut, n, rng)
    g1 = si["grid"]
    drop_t = g1.t(si["bars"] + 1)
    drop_s = int(round(drop_t * SR))
    cl, ci = cherry_lights(cut, n, drop_t, rng)
    g2 = ci["grid"]
    print(f"[{cut}] songs rendered in {time.time() - t0:.1f} s")

    stems = {k: Bus(n) for k in STEMS}
    for k in STEMS:
        stems[k].mix(sis[k], SIS_GAIN[k] * SIS_LEVEL)
        stems[k].mix(cl[k], CL_GAIN[k])

    # ---------------- the echo out's tail
    el, er = si["echo"]
    hp = np.full(n, 200.0)
    tail_end = drop_s + int(2.5 * SR)
    x = np.linspace(0, 1, tail_end - si["cut_s"])
    hp[si["cut_s"]:tail_end] = 200 * (1200 / 200) ** x
    hp[tail_end:] = 1200
    el = svf(el, hp, 0.1, "hp")
    er = svf(er, hp, 0.1, "hp")
    duck = sidechain_env(n, ci["kicks"], depth_db=3.0, attack=0.002, hold=0.01, release=0.15)
    echo = Bus(n)
    eg = SIS_GAIN["lead"] * SIS_LEVEL * ECHO_BOOST
    echo.l, echo.r = el * duck * eg, er * duck * eg
    # let it die by 3.2 s after the drop (it is about 50 dB down by then anyway)
    end = np.ones(n)
    a, b = drop_s + int(2.6 * SR), drop_s + int(3.2 * SR)
    end[a:b] = np.cos(np.linspace(0, np.pi / 2, b - a)) ** 2
    end[b:] = 0
    echo.gain_curve(end)
    verb = reverb(echo, make_ir(t60=1.2, predelay=0.01, seed=3, size=0.8))
    stems["echo-fx"].mix(echo, 1.0)
    stems["echo-fx"].mix(verb.gain_curve(end), 0.12)

    # ---------------- the reverse cymbal: echo bar beats 3 and 4, peaking on the drop
    rlen = (drop_s - si["send_s"]) / SR
    rl, rr = ins.reverse_cymbal(rng, rlen)
    stems["echo-fx"].add(drop_s - len(rl), (rl, rr), gain=REVERSE_CYMBAL)

    # ---------------- master: a high-pass, a gentle glue compressor, a true-peak limiter.
    # Every stage is linear or a gain curve, so the same chain applied to each stem gives stems
    # that sum to the master exactly.
    hp1 = butter_hp(24.0, 0.54)
    hp2 = butter_hp(24.0, 1.31)
    air = shelf(4500, 2.5, high=True)
    for k in STEMS:
        stems[k].apply(lambda s: eq(s, hp1, hp2, air))
    mix = Bus(n)
    for k in STEMS:
        mix.mix(stems[k])
    det = np.maximum(np.abs(mix.l), np.abs(mix.r))
    rms_db = 20 * np.log10(det[det > 1e-4]) if np.any(det > 1e-4) else np.array([-60.0])
    thresh = float(np.percentile(rms_db, 97)) - 7.0
    gc = comp_gain(det, thresh, 1.6, knee_db=8.0, attack_ms=30.0, release_ms=220.0)
    gain = 1.0
    ceiling = 10 ** (CEILING_DBTP / 20)
    for it in range(8):
        pl, pr = mix.l * gc * gain, mix.r * gc * gain
        tp = true_peak_env(pl, pr)
        gl = limiter_gain(tp, ceiling, look=144, release_ms=110.0)
        L = measure.lufs(pl * gl, pr * gl)
        err = TARGET_LUFS - L
        if abs(err) < 0.02:
            break
        gain *= 10 ** (err / 20)
    total_gain = gc * gain * gl
    for k in STEMS:
        stems[k].gain_curve(total_gain)
    master = Bus(n)
    for k in STEMS:
        master.mix(stems[k])
    # a short fade at the very end so the file closes on silence
    f = int(0.35 * SR)
    fo = np.ones(n)
    fo[n - f:] = np.cos(np.linspace(0, np.pi / 2, f)) ** 2
    master.gain_curve(fo)
    for k in STEMS:
        stems[k].gain_curve(fo)
    gr_db = -20 * np.log10(gl.min())
    gr_all = -20 * np.log10(gl)
    print(f"[{cut}] limiter: reducing at all {100 * np.mean(gr_all > 0.01):.1f}% of the time, "
          f"over 1 dB {100 * np.mean(gr_all > 1.0):.2f}%, over 2 dB {100 * np.mean(gr_all > 2.0):.2f}%; "
          f"where it peaks: {np.argmin(gl) / SR:.3f} s")
    comp_db = -20 * np.log10(gc.min())
    print(f"[{cut}] master: makeup {20 * np.log10(gain):+.1f} dB, glue up to {comp_db:.1f} dB, "
          f"limiter up to {gr_db:.1f} dB, {it + 1} passes")

    # ---------------- write
    os.makedirs(out_dir, exist_ok=True)
    drng = np.random.default_rng(5)
    write_wav(os.path.join(out_dir, f"{cut}.wav"), master.l, master.r, 24, drng)
    sd = os.path.join(out_dir, f"{cut}-stems")
    os.makedirs(sd, exist_ok=True)
    for k in STEMS:
        write_wav(os.path.join(sd, f"{k}.wav"), stems[k].l, stems[k].r, 24, None)

    # ---------------- tempo map
    bars = []
    for b in range(1, si["bars"] + 1):
        t = g1.t(b)
        bars.append({"bar": b, "song": "Say It Slower", "songBar": b, "bpm": SIS_BPM,
                     "start": round(t, 6), "sample": int(round(t * SR)), "frame30": int(round(t * 30))})
    for b in range(1, ci["bars"] + 1):
        t = g2.t(b)
        bars.append({"bar": si["bars"] + b, "song": "Cherry Lights", "songBar": b, "bpm": CL_BPM,
                     "start": round(t, 6), "sample": int(round(t * SR)), "frame30": int(round(t * 30))})
    end_t = g2.t(ci["bars"] + 1)
    tempo = {
        "length": round(n / SR, 6),
        "samples": n,
        "sampleRate": SR,
        "bars": bars,
        "drop": {"bar": si["bars"] + 1, "time": round(drop_t, 6), "sample": drop_s,
                 "frame30": int(round(drop_t * 30))},
        "echo": {
            "throw": {"time": round(si["send_s"] / SR, 6), "sample": si["send_s"],
                      "note": f"bar {si['bars']} beat 3: the lead goes into the delay"},
            "stop": {"time": round(si["cut_s"] / SR, 6), "sample": si["cut_s"],
                     "note": f"bar {si['bars']} beat 4's and: the dry song stops"},
            "delaySeconds": round(si["delay_samples"] / SR, 6),
            "delaySamples": round(si["delay_samples"], 3),
            "feedback": 0.55,
        },
        "accents": [{"bar": si["bars"] + b, "songBar": b, "time": round(g2.t(b), 6),
                     "what": "crash and stab" if b == 1 else "stab, after a small fill"}
                    for b in ci["accent_bars"]],
        "end": {"bar": si["bars"] + ci["bars"], "time": round(g2.t(ci["bars"]), 6),
                "note": "one stab, then the ringing E flat chord"},
        "ringOutFrom": round(end_t, 6),
    }
    print(f"[{cut}] written in {time.time() - t0:.1f} s")
    return tempo, si, ci, stems, master, (gr_db, comp_db)


def checks(cut, out_dir, tempo, si, ci, stems, master):
    path = os.path.join(out_dir, f"{cut}.wav")
    l, r, _, _ = measure.read_wav(path)
    res = {}
    res["integrated"] = round(measure.lufs(l, r), 2)
    res["truePeak"] = round(measure.true_peak_db(l, r), 2)
    res["samplePeak"] = round(20 * np.log10(max(np.abs(l).max(), np.abs(r).max())), 2)
    res["lra"] = round(measure.lra(l, r), 1)
    res["dc"] = [float(f"{l.mean():.2e}"), float(f"{r.mean():.2e}")]
    res["fullScaleSamples"] = int(np.sum(np.abs(l) > 0.999) + np.sum(np.abs(r) > 0.999))
    drop = tempo["drop"]["sample"]
    ts, st = measure.short_term(l, r)
    res["shortTermSayItSlower"] = round(float(np.max(st[(ts > 6) & (ts < drop / SR)])), 1)
    res["shortTermCherryLights"] = round(float(np.max(st[(ts > drop / SR + 3) & (ts < tempo["end"]["time"])])), 1)
    res["sectionLufsSayItSlower"] = round(measure.lufs(l[:drop], r[:drop]), 1)
    res["sectionLufsCherryLights"] = round(measure.lufs(l[drop:int(tempo["end"]["time"] * SR)],
                                                        r[drop:int(tempo["end"]["time"] * SR)]), 1)
    # mono compatibility: L/R correlation, and how much quieter a mono fold-down is
    res["lrCorrelation"] = round(float(np.corrcoef(l, r)[0, 1]), 2)
    mono = 0.5 * (l + r)
    res["monoFoldDownLu"] = round(measure.lufs(mono, mono) - res["integrated"], 2)
    # stems sum to the master
    sl = sum(measure.read_wav(os.path.join(out_dir, f"{cut}-stems", f"{k}.wav"))[0] for k in STEMS)
    res["stemSumErrorDb"] = round(20 * np.log10(np.abs(sl - l).max() + 1e-12), 1)
    # kicks on the grid: match a template at each scheduled kick in the kick-only render
    kick_track = si["kick_bus"].l + ci["kick_bus"].l
    offs_sis = measure.kick_offsets(kick_track, si["kicks"], ins.kick_soft(1.0)[:240])
    offs_cl = measure.kick_offsets(kick_track, ci["kicks"], ins.kick_punch(1.0)[:240])
    res["kicks"] = len(si["kicks"]) + len(ci["kicks"])
    res["kickMaxOffsetSamples"] = int(max(np.abs(offs_sis).max(initial=0), np.abs(offs_cl).max(initial=0)))
    # and those scheduled kicks are the grid's own beats
    g2 = ci["grid"]
    beat_samples = {int(round(g2.t(1, b) * SR)) for b in np.arange(0, ci["bars"] * 4)}
    res["clKicksOffGrid"] = int(sum(1 for k in ci["kicks"] if k not in beat_samples))
    g1 = si["grid"]
    beat_samples1 = {int(round(g1.t(1, b) * SR)) for b in np.arange(0, si["bars"] * 4, 0.25)}
    res["sisKicksOffGrid"] = int(sum(1 for k in si["kicks"] if k not in beat_samples1))
    # click at the hard stop and at the drop
    res["stopStepDb"] = round(measure.clicks_at(l, r, si["cut_s"]), 1)
    # the echo's half beat
    res["echoDelaySeconds"] = round(si["delay_samples"] / SR, 6)
    res["halfBeat112"] = round(30.0 / 112, 6)
    # bar times against the brief's numbers
    brief = {"preview": [0.000, 2.143, 4.286, 6.429, 8.571, 10.714, 12.857, 14.793, 16.728, 18.664, 20.599,
                         22.535, 24.470, 26.406],
             "trailer": [0.00, 2.14, 4.29, 6.43, 8.57, 10.71, 12.86, 15.00, 17.14, 19.08, 21.01, 22.95, 24.88,
                         26.82, 28.76, 30.69, 32.63, 34.56, 36.50, 38.43, 40.37, 42.31, 44.24, 46.18]}[cut]
    got = [b["start"] for b in tempo["bars"]]
    res["barTimesMaxErrorVsBrief"] = round(max(abs(a - b) for a, b in zip(got, brief)), 4)
    res["barCount"] = len(got)
    return res


def pictures(cut, out_dir, tempo):
    wav = os.path.join(out_dir, f"{cut}.wav")
    drop = tempo["drop"]["time"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-lavfi",
                    "showspectrumpic=s=1600x700:mode=combined:scale=log:fscale=log:legend=1:color=intensity",
                    os.path.join(out_dir, f"{cut}-spectrogram.png")], check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{drop - 2.6:.3f}", "-t", "5.2", "-i", wav, "-lavfi",
                    "showspectrumpic=s=1200x600:mode=combined:scale=log:fscale=log:legend=1:color=intensity",
                    os.path.join(out_dir, f"{cut}-transition.png")], check=True)
    waveform(cut, out_dir, tempo)


def waveform(cut, out_dir, tempo):
    """The master's waveform per stem, stacked, with bar lines (grey), the drop (red), the echo's
    throw and stop (yellow), and short-term loudness (white line on the master)."""
    from PIL import Image, ImageDraw
    W, H = 1800, 130
    rows = ["master"] + STEMS
    img = Image.new("RGB", (W, H * len(rows) + 20), (14, 16, 24))
    d = ImageDraw.Draw(img)
    n = tempo["samples"]
    xs = lambda s: int(s / n * (W - 1))
    for i, name in enumerate(rows):
        path = os.path.join(out_dir, f"{cut}.wav") if name == "master" else os.path.join(out_dir, f"{cut}-stems", f"{name}.wav")
        l, r, _, _ = measure.read_wav(path)
        m = np.maximum(np.abs(l), np.abs(r))
        cols = np.array_split(m, W)
        y0 = i * H + 10
        for b in tempo["bars"]:
            d.line([(xs(b["sample"]), y0), (xs(b["sample"]), y0 + H - 4)], fill=(50, 54, 70))
        for x, c in enumerate(cols):
            pk = c.max() if len(c) else 0
            rms = np.sqrt(np.mean(c ** 2)) if len(c) else 0
            hp = int(pk * (H / 2 - 6))
            hr = int(rms * (H / 2 - 6))
            cy = y0 + H // 2
            d.line([(x, cy - hp), (x, cy + hp)], fill=(70, 110, 170))
            d.line([(x, cy - hr), (x, cy + hr)], fill=(140, 190, 255))
        if name == "master":
            ts, st = measure.short_term(l, r)
            pts = [(int(t * SR / n * (W - 1)), y0 + int((-(v) - 6) / 30 * H)) for t, v in zip(ts, st) if v > -60]
            if len(pts) > 1:
                d.line(pts, fill=(255, 255, 255), width=2)
        d.text((6, y0 + 4), name, fill=(220, 220, 230))
        d.line([(xs(tempo["drop"]["sample"]), y0), (xs(tempo["drop"]["sample"]), y0 + H - 4)], fill=(230, 60, 60))
        for k in ("throw", "stop"):
            x = xs(tempo["echo"][k]["sample"])
            d.line([(x, y0), (x, y0 + H - 4)], fill=(230, 200, 60))
    img.save(os.path.join(out_dir, f"{cut}-waveform.png"))


def phone(cut, out_dir):
    wav = os.path.join(out_dir, f"{cut}.wav")
    subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "256000", "-q", "127", wav,
                    os.path.join(out_dir, f"{cut}.m4a")], check=True)
    if cut == "trailer":
        tmp = os.path.join(out_dir, "trailer-30s.wav")
        # 30 seconds around the drop: from bar 5 (the lead) to 30 s later
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "8.571429", "-t", "30", "-i", wav,
                        "-af", "afade=t=out:st=28.5:d=1.5", "-c:a", "pcm_s24le", tmp], check=True)
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "256000", "-q", "127", tmp,
                        os.path.join(out_dir, "trailer-30s.m4a")], check=True)
        os.remove(tmp)


def ffmpeg_loudness(path):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=peak=true",
                        "-f", "null", "-"], capture_output=True, text=True)
    lines = p.stderr.splitlines()
    out = {}
    for i, ln in enumerate(lines):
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
    out_dir = BUILD
    tempo_all = {}
    tp_path = os.path.join(out_dir, "tempo.json")
    if os.path.exists(tp_path):
        try:
            tempo_all = json.load(open(tp_path))
        except Exception:
            tempo_all = {}
    report = {}
    for cut in cuts:
        tempo, si, ci, stems, master, dyn = render(cut, out_dir)
        tempo_all[cut] = tempo
        res = checks(cut, out_dir, tempo, si, ci, stems, master)
        res["limiterMaxGrDb"] = round(dyn[0], 2)
        res["glueMaxGrDb"] = round(dyn[1], 2)
        res["ffmpeg"] = ffmpeg_loudness(os.path.join(out_dir, f"{cut}.wav"))
        pictures(cut, out_dir, tempo)
        phone(cut, out_dir)
        report[cut] = res
        print(json.dumps({cut: res}, indent=1))
    tempo_all["about"] = ("Bar start times in seconds from the first sample, from the tempo (112 and 124 BPM). "
                          "sample is at 48 kHz; frame30 is the nearest frame at 30 fps.")
    json.dump(tempo_all, open(tp_path, "w"), indent=1)
    json.dump(report, open(os.path.join(out_dir, "checks.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
