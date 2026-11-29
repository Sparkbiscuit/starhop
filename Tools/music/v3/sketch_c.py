#!/usr/bin/env python3
"""Sketch C, "Pressure": the John Summit lean. G# minor, 125 BPM, about 38 s.

A playful filtered opening (Skyline Heat "Pressure Drop" piano and a far-off female vocal), then a
big clean kick, a rolling octave bass that never leaves the root (Tech House "Echo Octave Bass" with
a saturated sub under it), pumping synth chords and the vocal's D#5 syllables chopped into a
driving 8th-and-16th hook. Kick: Backlight Bounce "Cosmic Harmony Kick 01", which already sits on G#1.
"""
import numpy as np

import kit
import loops
from mixer import Channel, Song
from sketch_b import main

T = 125
BARS = 20
NAME = "c-pressure"


def build():
    rng = np.random.default_rng(5)
    s = Song(T, BARS, tail_beats=6)
    L = lambda n, semis=0: loops.load(n, T, semis)  # noqa: E731

    piano = L("Pressure Drop Piano Chords 01")
    chords = L("Pressure Drop Synth Chords 01")
    vox2 = L("Pressure Drop Vox 02")
    vox1 = L("Pressure Drop Vox 01")
    bass = L("Echo Octave Bass")
    hats = L("Driving Hat Topper")
    hats2 = L("Grooving Hat Topper 01")
    maracas = L("Maracas Topper")
    claps = L("Disco Clap Beat")
    fill = L("Pressure Drop Snare Fill")
    riser = L("Pressure Drop Riser")
    swell = L("Cymbal Swell")
    boom = L("Deep Space Boomer 01")
    kick = kit.kick("Cosmic Harmony Kick 01", to_hz=51.9, length=0.40)

    s.track("kick", Channel(hp=0, eqs=[("peak", 52, 2.5, 1.2), ("peak", 320, -3.0, 1.5), ("high", 5000, 1.5)],
                            mono_below=0, gain=-9.0))
    s.track("bass", Channel(hp=40, eqs=[("low", 180, 1.0), ("peak", 900, 1.5, 1.0), ("peak", 3000, -2.0, 1.0)],
                            sat=0.35, comp=(-20, 3.0, 5, 80), duck=10.0, duck_release=0.16, gain=-2.0))
    s.track("sub", Channel(hp=28, lp=95, sat=0.4, duck=12.0, duck_release=0.16, gain=-6.0))
    s.track("piano", Channel(hp=90, eqs=[("low", 260, 2.0), ("peak", 3000, -2.5, 1.2)], sat=0.2,
                             comp=(-26, 2.0, 15, 150), duck=5.0, rev=0.2, dly=0.08, gain=3.0))
    s.track("chords", Channel(hp=130, eqs=[("low", 300, 2.0), ("peak", 3500, -2.5, 1.2)], sat=0.25, duck=9.0,
                              duck_release=0.22, rev=0.15, width=1.5, gain=3.0))
    s.track("vox", Channel(hp=150, eqs=[("peak", 280, 1.0, 1.0), ("peak", 3200, -2.0, 2.0), ("high", 10000, 1.5)],
                           sat=0.2, comp=(-24, 3.0, 4, 80), rev=0.28, dly=0.2, gain=10.0))
    s.track("chops", Channel(hp=200, eqs=[("peak", 3200, -2.5, 1.5)], sat=0.3, comp=(-22, 3.0, 2, 60), rev=0.15,
                             dly=0.15, gain=9.0, width=1.1))
    s.track("drums", Channel(hp=250, eqs=[("peak", 4500, -2.5, 1.0)], width=1.2, gain=-4.0))
    s.track("claps", Channel(hp=200, eqs=[("peak", 2500, -1.5, 1.0)], rev=0.15, gain=-3.0))
    s.track("fx", Channel(hp=180, rev=0.25, width=1.3, gain=-6.0))

    d5 = kit.cut(vox2, 2.21, 0.26, fade_out=0.02)   # D#5
    d5b = kit.cut(vox2, 3.22, 0.24, fade_out=0.02)  # D#5, another take of it
    b4 = kit.cut(vox2, 7.70, 0.23, fade_out=0.02)   # B4, the minor third

    def hook(bar, gain_db=0.0):
        pat = [(0.5, d5), (1.0, d5b), (1.5, d5), (1.75, d5b), (2.5, d5), (3.0, b4), (3.5, d5), (3.75, d5b)]
        for bt, syl in pat:
            s.hit("chops", syl, bar, bt + rng.normal(0, 0.01), gain_db=gain_db + rng.normal(0, 1.2))

    # ---- opening (bars 1-4): filtered piano, shaker, a voice far off, bass teased in
    s.section("intro", 1)
    s.place("piano", piano, 1, beats=16, fade_in=0.2)
    s.automate("piano", "lp", 1, 5, 1000, 4500, curve=1.3)
    s.place("drums", maracas, 1, beats=16, gain_db=-1)
    s.place("vox", vox1, 2, beats=8, gain_db=-3)
    s.automate("vox", "lp", 1, 5, 2000, 6000)
    s.place("bass", bass, 3, beats=8, gain_db=-4)
    s.automate("bass", "lp", 3, 5, 150, 400)

    # ---- build (bars 5-8): kick in, bass opens, chops start, fill and riser
    s.section("build", 5)
    s.kick_grid(5, 9, beats=(0, 1, 2, 3))
    for b in range(5, 9):
        for bt in range(4):
            if not (b == 8 and bt == 3):
                s.hit("kick", kick, b, bt, gain_db=-5)
    s.place("piano", piano, 5, beats=16, gain_db=-4)
    s.place("bass", bass, 5, beats=16, gain_db=-6)
    s.automate("bass", "lp", 5, 9, 300, 1200, curve=2.0)
    s.place("drums", hats2, 5, beats=16, gain_db=-3)
    s.place("claps", claps, 7, beats=8, gain_db=-3)
    s.place("vox", vox2, 5, beats=16, gain_db=-4)
    hook(7, gain_db=-6)
    hook(8, gain_db=-4)
    s.place("drums", fill, 8, beats=4, gain_db=0)
    s.place("fx", riser, 5, beats=16, src_beat=16, gain_db=-1)
    s.place("fx", swell, 5, beats=16, src_beat=4, gain_db=-2)

    # ---- drop (bars 9-16)
    s.section("drop", 9)
    s.kick_grid(9, 17)
    for b in range(9, 17):
        for bt in range(4):
            s.hit("kick", kick, b, bt)
    s.place("fx", boom, 9, beats=8, gain_db=0)
    s.place("bass", bass, 9, beats=32)
    s.place("sub", bass, 9, beats=32)
    s.place("chords", chords, 9, beats=32, gain_db=-2)
    s.place("piano", piano, 9, beats=32, gain_db=-5)
    s.place("drums", hats, 9, beats=32)
    s.place("drums", hats2, 13, beats=16, gain_db=-4)
    s.place("drums", maracas, 9, beats=32, gain_db=-6)
    s.place("claps", claps, 9, beats=32)
    s.place("vox", vox1, 9, beats=16, gain_db=-1)
    s.place("vox", vox1, 13, beats=16, gain_db=-2)
    for b in range(9, 17):
        hook(b, gain_db=0 if b % 4 not in (1,) else -2)

    # ---- hold and button (bars 17-20)
    s.section("ride", 17)
    s.kick_grid(17, 20)
    for b in range(17, 20):
        for bt in range(4):
            s.hit("kick", kick, b, bt)
    s.place("bass", bass, 17, beats=12)
    s.place("sub", bass, 17, beats=12)
    s.place("chords", chords, 17, beats=12, gain_db=-3)
    s.place("drums", hats, 17, beats=12)
    s.place("claps", claps, 17, beats=12)
    for b in range(17, 20):
        hook(b, gain_db=-1)
    s.place("drums", fill, 19, beats=4, gain_db=-2)
    s.kick_grid(20, 21, beats=(0,))
    s.hit("kick", kick, 20, 0)
    s.place("fx", boom, 20, beats=6, gain_db=-2, fade_out=1.5)
    s.place("piano", piano, 20, beats=4, gain_db=-3, fade_out=1.5)
    s.hit("chops", d5, 20, 0.0, gain_db=-2)
    return s


if __name__ == "__main__":
    main(build, NAME, drop=(9, 17), intro=(1, 5), master_db=-14.0, ceiling_dbtp=-1.5, rev_t60=1.8,
         dly_beats=0.75, master_eq=(("low", 220, 0.5, 0), ("high", 9000, 1.5, 0)), glue=(-1.0, 2.0, 30.0, 200.0))
