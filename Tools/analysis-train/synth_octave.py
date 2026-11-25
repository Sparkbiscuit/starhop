"""Synthetic drum loops with known tempos, read by the app's own analyzer: the octave model's training data.

    build/analysis-train-venv/bin/python -I Tools/analysis-train/synth_octave.py [--count 480] [--eval PATH]

The octave model may not train on GiantSteps (evaluation only), Apple previews (evaluation only) or anyone's
own files, and fma-keys has no tempo labels, so its training data is ours (docs/plans/analyzer.md, section 2,
"synthetic"): loops in the styles whose octave is the question, each written as a 30-second WAV under
build/analysis-train/synth/, read through `analysis-eval features` (the clip pipeline, as a preview is read),
then deleted. What's kept is build/analysis-train/synth-octave.jsonl (feature lines) and
synth-octave-labels.json (the tempo each loop was made at, in analysis-eval's labels format).

Styles, with the tempo a DJ app would publish:
- house, techno, hard dance: four on the floor, 118 to 155
- drum and bass: two-step kick and snare at 165 to 178 (published fast, read half by the fold)
- footwork: syncopated kicks at 155 to 165
- dubstep: half-time kick and snare at 138 to 145 (published at the fast level)
- hip-hop: boom-bap at 82 to 98, swung or straight (published at the slow level)
- pop and rock: kick and backbeat at 96 to 130
Each loop varies its sounds, levels, swing, hat density, bass line, a pad and noise, by a fixed seed.
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
FS = 22050
SECONDS = 30
SEED = 2026

STYLES = {
    # name: (tempo range, weight)
    "house": ((118, 132), 3),
    "techno": ((124, 140), 2),
    "hard-dance": ((145, 155), 1),
    "drum-and-bass": ((165, 178), 3),
    "footwork": ((155, 165), 1),
    "dubstep": ((138, 145), 2),
    "hip-hop": ((82, 98), 3),
    "pop": ((96, 130), 2),
}


def env(n, decay):
    t = np.arange(n) / FS
    return np.exp(-t / decay)


def kick(rng):
    n = int(0.35 * FS)
    t = np.arange(n) / FS
    f0, f1 = rng.uniform(110, 170), rng.uniform(40, 60)
    freq = f1 + (f0 - f1) * np.exp(-t / rng.uniform(0.02, 0.05))
    body = np.sin(2 * np.pi * np.cumsum(freq) / FS) * env(n, rng.uniform(0.08, 0.2))
    click = rng.standard_normal(n) * env(n, 0.004) * rng.uniform(0.1, 0.4)
    return body + click


def bandnoise(rng, n, lo, hi):
    x = rng.standard_normal(n)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / FS)
    spec[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(spec, n)


def snare(rng):
    n = int(0.25 * FS)
    noise = bandnoise(rng, n, rng.uniform(800, 1500), rng.uniform(5000, 9000))
    noise /= np.max(np.abs(noise)) + 1e-9
    tone = np.sin(2 * np.pi * rng.uniform(170, 240) * np.arange(n) / FS)
    return (noise * rng.uniform(0.6, 1.0) + 0.4 * tone) * env(n, rng.uniform(0.04, 0.1))


def hat(rng, open_=False):
    n = int((0.25 if open_ else 0.06) * FS)
    x = bandnoise(rng, n, rng.uniform(3000, 5000), 10500)
    x /= np.max(np.abs(x)) + 1e-9
    return x * env(n, 0.12 if open_ else rng.uniform(0.01, 0.025))


def bass_note(rng, freq, length):
    n = int(length * FS)
    t = np.arange(n) / FS
    x = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(4 * np.pi * freq * t)
    return x * env(n, length * rng.uniform(0.3, 0.8))


def place(out, sound, at, gain):
    i = int(at * FS)
    if i >= len(out):
        return
    j = min(len(out), i + len(sound))
    out[i:j] += gain * sound[: j - i]


def pattern(style, rng):
    """Steps (16 a bar) for kick, snare, closed hat, open hat and bass, and the swing."""
    k, s, h, o, b = set(), set(), set(), set(), set()
    swing = 0.0
    if style in ("house", "techno", "hard-dance"):
        k = {0, 4, 8, 12}
        s = {4, 12} if rng.random() < 0.7 else set()
        o = {2, 6, 10, 14} if rng.random() < 0.8 else set()
        h = set(range(16)) if rng.random() < 0.5 else set(range(0, 16, 2))
        b = {2, 6, 10, 14} if style == "house" else ({1, 3, 5, 7, 9, 11, 13, 15} if rng.random() < 0.5 else set())
    elif style == "drum-and-bass":
        k = {0, 10} if rng.random() < 0.6 else {0, 7, 10}
        s = {4, 12}
        h = set(range(0, 16, 2)) if rng.random() < 0.5 else set(range(16))
        b = {0, 10}
    elif style == "footwork":
        k = {0, 3, 6, 10, 13} if rng.random() < 0.5 else {0, 3, 8, 11}
        s = {8} if rng.random() < 0.5 else {4, 12}
        h = set(range(0, 16, 2))
        b = set(k)
    elif style == "dubstep":
        # A bar of 16 sixteenths at the fast level: kick on 1, snare on 3 (half-time).
        k = {0} if rng.random() < 0.5 else {0, 3}
        s = {8}
        h = set(range(0, 16, 2)) if rng.random() < 0.6 else set(range(16))
        b = {0, 6, 10} if rng.random() < 0.5 else {0, 8}
    elif style == "hip-hop":
        k = {0, 7, 10} if rng.random() < 0.5 else {0, 6, 10, 11}
        s = {4, 12}
        h = set(range(0, 16, 2)) if rng.random() < 0.7 else set(range(16))
        b = set(k)
        swing = rng.uniform(0, 0.33) if rng.random() < 0.6 else 0.0
    elif style == "pop":
        k = {0, 8} if rng.random() < 0.5 else {0, 6, 8}
        s = {4, 12}
        h = set(range(0, 16, 2))
        o = {14} if rng.random() < 0.3 else set()
        b = {0, 6, 8, 14}
    return k, s, h, o, b, swing


def loop(style, bpm, rng):
    out = np.zeros(SECONDS * FS)
    k, s, h, o, b, swing = pattern(style, rng)
    kd, sd = kick(rng), snare(rng)
    hats = [hat(rng) for _ in range(4)]
    oh = hat(rng, open_=True)
    step = 60 / bpm / 4
    root = rng.uniform(41, 62)
    notes = [root * 2 ** (i / 12) for i in rng.choice([0, 3, 5, 7, 10], size=4)]
    gains = {"k": rng.uniform(0.6, 1), "s": rng.uniform(0.3, 0.8), "h": rng.uniform(0.05, 0.25), "b": rng.uniform(0.1, 0.4)}
    t0 = rng.uniform(0, 0.4)
    nsteps = int((SECONDS - t0) / step)
    for i in range(nsteps):
        pos = i % 16
        at = t0 + i * step + (swing * step if pos % 2 == 1 else 0)
        if pos in k:
            place(out, kd, at, gains["k"])
        if pos in s:
            place(out, sd, at, gains["s"] * rng.uniform(0.85, 1))
        if pos in h:
            place(out, hats[i % 4], at, gains["h"] * rng.uniform(0.6, 1))
        if pos in o:
            place(out, oh, at, gains["h"] * 0.8)
        if pos in b:
            place(out, bass_note(rng, notes[(i // 16) % 4], step * 2), at, gains["b"])
    if rng.random() < 0.6:  # a pad: a held chord, changing every two bars
        bar = 16 * step
        t = np.arange(len(out)) / FS
        chord = np.zeros(len(out))
        for c in range(int(SECONDS / (2 * bar)) + 1):
            a, z = int(c * 2 * bar * FS), int(min(len(out), (c + 1) * 2 * bar * FS))
            base = root * 4 * 2 ** (rng.choice([0, 3, 5, 7, 8, 10]) / 12)
            for ratio in (1, 2 ** (3 / 12) if rng.random() < 0.5 else 2 ** (4 / 12), 1.5):
                chord[a:z] += np.sin(2 * np.pi * base * ratio * t[a:z])
        out += chord * rng.uniform(0.02, 0.08)
    out += rng.standard_normal(len(out)) * rng.uniform(0.001, 0.01)
    out /= np.max(np.abs(out)) + 1e-9
    return out * rng.uniform(0.5, 0.95)


def write_wav(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(FS)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def main(argv):
    p = argparse.ArgumentParser(description="Synthetic octave material.")
    p.add_argument("--count", type=int, default=480)
    p.add_argument("--seed", type=int, default=SEED)
    p.add_argument("--eval", default=os.path.join(REPO, "build", "analysis-eval-release", "release", "analysis-eval"))
    p.add_argument("--out", default=os.path.join(REPO, "build", "analysis-train"))
    p.add_argument("--batch", type=int, default=60, help="loops written before each features run (disk)")
    a = p.parse_args(argv)
    if not os.path.exists(a.eval):
        sys.exit(f"no analysis-eval at {a.eval}; build it in release (Tools/analysis-eval/README.md)")
    rng = np.random.default_rng(a.seed)
    names = list(STYLES)
    weights = np.array([STYLES[n][1] for n in names], dtype=float)
    weights /= weights.sum()
    tracks = []
    lines_path = os.path.join(a.out, "synth-octave.jsonl")
    work = os.path.join(a.out, "synth")
    os.makedirs(a.out, exist_ok=True)
    with open(lines_path, "w"):
        pass
    for start in range(0, a.count, a.batch):
        shutil.rmtree(work, ignore_errors=True)
        os.makedirs(work)
        for i in range(start, min(a.count, start + a.batch)):
            style = names[rng.choice(len(names), p=weights)]
            lo, hi = STYLES[style][0]
            bpm = round(float(rng.uniform(lo, hi)), 1)
            ident = f"synth{i:04d}"
            write_wav(os.path.join(work, ident + ".wav"), loop(style, bpm, rng))
            tracks.append({"id": ident, "artist": "Starhop", "title": f"{style} loop at {bpm}", "genre": style,
                           "split": "train", "bpm": bpm})
        batch_out = os.path.join(a.out, "synth-batch.jsonl")
        subprocess.run([os.path.join(REPO, "Tools", "time-limit.sh"), "900", a.eval, "features", work, "--out", batch_out],
                       check=True, capture_output=True)
        with open(batch_out) as f, open(lines_path, "a") as g:
            g.write(f.read())
        os.remove(batch_out)
        print(f"{min(a.count, start + a.batch)}/{a.count} loops read", flush=True)
    shutil.rmtree(work, ignore_errors=True)
    labels = {"set": "synth-octave", "kind": "preview", "about": "Synthetic drum loops (Tools/analysis-train/synth_octave.py, seed "
              f"{a.seed}), made by Starhop: tempo as made. Training data for the octave model.", "tracks": tracks}
    with open(os.path.join(a.out, "synth-octave-labels.json"), "w") as f:
        json.dump(labels, f, indent=1)
    print(f"wrote {lines_path} and synth-octave-labels.json")


if __name__ == "__main__":
    main(sys.argv[1:])
