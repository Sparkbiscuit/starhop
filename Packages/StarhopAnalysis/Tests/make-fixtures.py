#!/usr/bin/env python3
"""Makes the two synthetic fixtures the full-track tests decode: an MP3 and a FLAC that AVFoundation can't
write. Five seconds of a drum loop at 124 BPM over an A minor pad, mono, 16 kHz, peaking at -10.5 dBFS so the FLAC stays small. Nothing recorded.

    python3 Packages/StarhopAnalysis/Tests/make-fixtures.py <scratch dir under build/>

Needs `lame` (Homebrew) for the MP3 and `afconvert` (macOS) for the FLAC. Writes into
Tests/StarhopAnalysisTests/Fixtures/.
"""
import math
import os
import struct
import subprocess
import sys
import wave

RATE = 16000
SECONDS = 5.0
BPM = 124.0


def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def loop():
    n = int(SECONDS * RATE)
    x = [0.0] * n
    seed = 11

    def rnd():
        nonlocal seed
        seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF
        return seed / 4294967296.0 - 0.5

    a = math.exp(-2 * math.pi * 1500 / RATE)
    lp = 0.0
    sub = midi_hz(33)
    for i in range(n):
        t = i / RATE
        pad = sum(2 * ((t * midi_hz(m)) % 1.0) - 1 for m in (57, 60, 64))
        lp = (1 - a) * pad * 0.2 + a * lp
        x[i] = 0.1 * math.sin(2 * math.pi * sub * t) + lp
    beat = 60 / BPM
    k = 0
    t = 0.0
    while t < SECONDS:
        start = int(round(t * RATE))
        phase = 0.0
        for j in range(int(0.15 * RATE)):
            if start + j >= n:
                break
            tt = j / RATE
            phase += 2 * math.pi * (45 + 120 * math.exp(-tt / 0.02)) / RATE
            x[start + j] += 0.7 * math.sin(phase) * math.exp(-tt / 0.06)
        for half in range(2):
            hs = start + int(half * beat / 2 * RATE)
            for j in range(int(0.03 * RATE)):
                if hs + j >= n:
                    break
                x[hs + j] += 0.12 * rnd() * math.exp(-j / RATE / 0.008)
        t += beat
        k += 1
    peak = max(abs(v) for v in x)
    return [v * 0.3 / peak for v in x]


def main():
    scratch = sys.argv[1]
    os.makedirs(scratch, exist_ok=True)
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "StarhopAnalysisTests", "Fixtures")
    os.makedirs(out, exist_ok=True)
    wav = os.path.join(scratch, "loop-124-a-minor.wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v)) * 32767)) for v in loop()))
    subprocess.run(["lame", "--quiet", "-m", "m", "-b", "48", wav, os.path.join(out, "loop-124-a-minor.mp3")], check=True)
    subprocess.run(["afconvert", "-f", "flac", "-d", "flac", wav, os.path.join(out, "loop-124-a-minor.flac")], check=True)


if __name__ == "__main__":
    main()
