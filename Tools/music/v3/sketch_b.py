#!/usr/bin/env python3
"""Sketch B, "Daylight": the Porter Robinson lean. D major, 124 BPM, about 35 s.

Bright, nostalgic chords (Prismatica "Solaris" piano, synth chords, synth chords) under a chopped,
re-pitched female vocal; a quiet filtered-piano opening that earns a four-on-the-floor lift with a
rolling bass. Kick: "Falling For You Kick" (Backlight Bounce) cut to a one-shot, tuned to A1.
"""
import sys

import kit
import loops
from mixer import Channel, Song, report, stem_table

T = 124
BARS = 18
NAME = "b-daylight"


def build():
    s = Song(T, BARS, tail_beats=6)
    L = lambda n, semis=0: loops.load(n, T, semis)  # noqa: E731

    piano1, piano5 = L("Solaris Piano Chords 01"), L("Solaris Piano Chords 05")
    synth = L("Solaris Synth Chords 01")
    pad = L("Solaris Synth Chords 03")
    pad2 = L("Solaris Synth Chords 02")
    bass = L("Solaris Synth Bass 01")
    vox = L("Solaris Chopped Vox")
    arp = L("Solaris Synth Arpeggio")
    chimes = L("Solaris Bar Chimes")
    shaker = L("Solaris Shaker 01")
    perc = L("Solaris Percussion Topper")
    claps = L("Solaris Claps 01")
    beat = L("Solaris Beat 03")
    build_ = L("Solaris Drum Build")
    riser = L("Solaris Riser FX")
    kick = kit.kick("Falling For You Kick", to_hz=55.0, length=0.40)

    s.track("kick", Channel(hp=0, eqs=[("peak", 55, 2.0, 1.2), ("peak", 280, -3.0, 1.5), ("high", 6000, 1.5)],
                            mono_below=0, gain=-4.0))
    s.track("bass", Channel(hp=32, eqs=[("peak", 90, 2.0, 0.9), ("peak", 220, 1.5, 1.0)], sat=0.3,
                            comp=(-24, 3.0, 8, 90), duck=9.0, duck_release=0.2, gain=1.5))
    s.track("piano", Channel(hp=70, eqs=[("low", 260, 3.0), ("peak", 3200, -2.5, 1.2), ("high", 9000, 1.0)],
                             sat=0.2, comp=(-26, 2.0, 15, 150), duck=4.0, rev=0.22, dly=0.06, gain=2.0))
    s.track("synth", Channel(hp=120, eqs=[("low", 300, 2.0), ("peak", 3500, -3.0, 1.2)], sat=0.2, duck=6.0, rev=0.15,
                             width=1.3, gain=-1.0))
    s.track("pad", Channel(hp=120, eqs=[("low", 300, 2.5), ("peak", 2500, -2.5, 1.0)], duck=7.0, rev=0.2, width=1.4,
                           gain=-1.0))
    s.track("vox", Channel(hp=140, eqs=[("peak", 250, 1.0, 1.0), ("peak", 3000, -2.5, 2.0), ("high", 10000, 1.5)],
                           sat=0.15, comp=(-22, 2.5, 4, 80), rev=0.3, dly=0.18, gain=3.5))
    s.track("chops", Channel(hp=300, eqs=[("peak", 3500, -3.0, 1.5)], rev=0.35, dly=0.25, gain=-6.0, width=1.2))
    s.track("arp", Channel(hp=250, eqs=[("peak", 3000, -2.0, 1.2)], duck=5.0, rev=0.2, dly=0.2, width=1.3, gain=-4.0))
    s.track("chimes", Channel(hp=700, rev=0.4, dly=0.15, width=1.4, gain=-6.0))
    s.track("drums", Channel(hp=220, eqs=[("peak", 4000, -2.5, 1.0)], gain=-3.0, duck=2.0))
    s.track("perc", Channel(hp=300, eqs=[("peak", 4500, -2.0, 1.0)], gain=-4.0, width=1.3))
    s.track("claps", Channel(hp=200, eqs=[("peak", 2500, -1.5, 1.0)], rev=0.18, gain=-2.0))
    s.track("fx", Channel(hp=250, rev=0.2, width=1.3, gain=-6.0))

    # ---- opening (bars 1-4): filtered piano, sparkle, a voice far away
    s.section("intro", 1)
    s.place("piano", piano1, 1, beats=16, fade_in=0.4)
    s.automate("piano", "lp", 1, 5, 900, 7000, curve=1.6)
    s.place("chimes", chimes, 1, beats=8, gain_db=-3)
    s.place("chimes", chimes, 3, beats=8, gain_db=-5)
    s.place("pad", pad2, 3, beats=8, fade_in=2.5, gain_db=-8)
    s.automate("pad", "lp", 3, 5, 600, 2500, curve=1.5)
    s.place("vox", vox, 2, beats=4, src_beat=4, gain_db=-7)
    s.automate("vox", "lp", 1, 4, 1800, 5000)
    s.place("vox", vox, 4, beats=4, src_beat=12, gain_db=-4)

    # ---- lift (bars 5-8): arp, shaker, filtered bass, claps, build
    s.section("build", 5)
    s.place("piano", piano1, 5, beats=16, src_beat=16)
    s.place("pad", pad2, 5, beats=16, src_beat=16, gain_db=-5)
    s.automate("pad", "lp", 5, 9, 1200, 9000, curve=1.5)
    s.place("arp", arp, 5, beats=16)
    s.place("perc", shaker, 5, beats=16, gain_db=-2)
    s.place("bass", bass, 5, beats=16, src_beat=16)
    s.automate("bass", "lp", 5, 9, 180, 1400, curve=1.4)
    s.place("claps", claps, 7, beats=8)
    s.place("drums", build_, 7, beats=8, src_beat=8)
    s.place("fx", riser, 5, beats=16, src_beat=16, gain_db=2)
    s.place("vox", vox, 6, beats=4, src_beat=20, gain_db=-2)
    s.place("vox", vox, 8, beats=3.5, src_beat=28, fade_out=0.08)
    s.automate("piano", "gain", 8, 9, 0, -10, curve=3.0)

    # ---- the lift lands (bars 9-16)
    s.section("drop", 9)
    s.kick_grid(9, 17)
    for b in range(9, 17):
        for bt in range(4):
            s.hit("kick", kick, b, bt)
    s.place("bass", bass, 9, beats=32)
    s.place("piano", piano5, 9, beats=32, gain_db=-2)
    s.place("synth", synth, 9, beats=32)
    s.place("pad", pad, 9, beats=32, gain_db=-3)
    s.place("drums", beat, 9, beats=32)
    s.place("claps", claps, 9, beats=32, gain_db=-2)
    s.place("perc", perc, 9, beats=32)
    s.place("perc", shaker, 9, beats=32, gain_db=-4)
    s.place("arp", arp, 13, beats=16, gain_db=-2)
    s.place("chimes", chimes, 9, beats=8, gain_db=-4)
    s.place("chimes", chimes, 13, beats=8, gain_db=-6)
    # the hook: the vocal's four phrases in their home bars
    for b, src in ((10, 4), (12, 12), (14, 20), (16, 28)):
        s.place("vox", vox, b, beats=4, src_beat=src)
    # answers in the gaps: the held A4 syllable an octave up, stuttered 8ths into 16ths
    a4 = kit.cut(vox, 5.22, 0.45, fade_out=0.03, semis=12)
    e4 = kit.cut(vox, 21.96, 0.5, fade_out=0.04, semis=12)
    for b in (9, 11, 13, 15):
        for i, bt in enumerate((1.0, 1.5, 2.0, 2.5, 2.75, 3.0, 3.25, 3.5)):
            s.hit("chops", a4 if b != 15 else e4, b, bt, gain_db=-3 + i * 0.6)

    # ---- the button (bar 17)
    s.section("end", 17)
    s.kick_grid(17, 18, beats=(0,))
    s.hit("kick", kick, 17, 0)
    s.place("piano", piano1, 17, beats=4, gain_db=-1, fade_out=1.5)
    s.place("pad", pad, 17, beats=4, gain_db=-5, fade_out=1.5)
    s.place("vox", vox, 17, beats=4, src_beat=4, gain_db=-3, fade_out=0.5)
    s.place("chimes", chimes, 17, beats=8, gain_db=-4, fade_out=2.0)
    return s


def main(build_fn, name, drop=(9, 17), intro=(1, 5), **mix):
    s = build_fn()
    s.mix(**mix)
    for k, v in report(s).items():
        print(f"{k}: {v}")
    print("drop stems:", stem_table(s, *drop))
    print("intro stems:", stem_table(s, *intro))
    if "--write" in sys.argv:
        out = f"/Users/nichris/Desktop/Starhop/build/music/v3/sketches/{name}.m4a"
        wav = s.write(out, "/Users/nichris/Desktop/Starhop/build/music/v3/scratch")
        print("wrote", out, wav)
    if "--keep-cache" not in sys.argv:
        loops.clear_cache()
    return s


if __name__ == "__main__":
    main(build, NAME, master_db=-14.0, ceiling_dbtp=-1.5, rev_t60=2.4, dly_beats=0.75,
         master_eq=(("low", 220, 1.0, 0), ("peak", 3500, -1.5, 0.8)), glue=(-1.0, 2.0, 30.0, 200.0))
