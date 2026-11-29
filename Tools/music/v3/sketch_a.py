#!/usr/bin/env python3
"""Sketch A, "Close": the Fred again.. lean. G minor, 126 BPM, about 38 s.

Starts like a voice memo: Oak Felder's "The Way" piano and a sung line through a phone-band filter.
The piano opens up, a chopped riff made from the singer's own syllables (D4, the one note that sits
in every chord of the progression; G3 and C4 only where the chord holds them) becomes the hook,
and a four-on-the-floor kick with the piano bass and a sub lands it. Drums from Backlight Bounce
"Heavy Conversations". Kick: that pack's kick, retuned to G1.
"""
import numpy as np

import kit
import loops
from mixer import Channel, Song
from sketch_b import main

T = 126
BARS = 20
NAME = "a-close"

# chord of each bar of the 8-bar progression, for picking the chop syllable (D works everywhere)
GM_BARS = {2, 6, 7}     # G minor colour: a G3 syllable fits
C_BARS = {4, 6}         # F minor / C7sus: a C4 syllable fits


def build():
    rng = np.random.default_rng(11)
    s = Song(T, BARS, tail_beats=6)
    L = lambda n, semis=0: loops.load(n, T, semis)  # noqa: E731

    piano = L("The Way Piano Progression")
    pbass = L("The Way Piano Bass")
    lyric = L("The Way Lyric Main")
    harm = L("The Way Lyric Harmony")
    hats = L("Heavy Conversations Hi-Hat")
    claps = L("Heavy Conversations Claps")
    topper = L("Heavy Conversations Topper 01")
    shaker = L("Cosmic Harmony Shaker")
    kick = kit.kick("Heavy Conversations Kick", to_hz=49.0, length=0.42)

    d_short = kit.cut(lyric, 2.27, 0.24, fade_out=0.015)
    d_long = kit.cut(lyric, 7.90, 0.80, fade_out=0.04)
    g3 = kit.cut(lyric, 6.66, 0.45, fade_out=0.03)
    c4 = kit.cut(lyric, 10.92, 0.45, fade_out=0.03)
    swell = kit.cut(lyric, 7.90, 0.9, fade_in=0.01, fade_out=0.01)
    swell = (swell[0][::-1].copy(), swell[1][::-1].copy())

    s.track("kick", Channel(hp=0, eqs=[("peak", 50, 2.0, 1.2), ("peak", 300, -2.5, 1.5), ("high", 5000, 1.0)],
                            mono_below=0, gain=-4.0))
    s.track("sub", Channel(hp=28, lp=110, sat=0.35, duck=10.0, duck_release=0.2, gain=-4.0))
    s.track("pbass", Channel(hp=45, eqs=[("low", 200, 1.5), ("peak", 2500, -2.0, 1.0)], sat=0.25,
                             comp=(-22, 2.5, 10, 120), duck=7.0, duck_release=0.2, gain=0.0))
    s.track("piano", Channel(hp=60, eqs=[("low", 250, 2.0), ("peak", 3000, -2.5, 1.2)], sat=0.25,
                             comp=(-26, 2.0, 15, 160), duck=3.5, rev=0.2, dly=0.05, gain=1.0))
    s.track("piano_memo", Channel(hp=170, eqs=[("peak", 3000, -2.0, 1.2)], sat=0.3, rev=0.15, width=0.7,
                                  gain=0.0))
    s.track("memo", Channel(hp=380, lp=3400, eqs=[("peak", 1200, 3.0, 0.8)], sat=0.5, rev=0.12, width=0.3,
                            gain=-2.0))
    s.track("lyric", Channel(hp=120, eqs=[("peak", 250, 1.0, 1.0), ("peak", 3200, -2.5, 2.0), ("high", 10000, 1.5)],
                             sat=0.2, comp=(-22, 3.0, 4, 80), rev=0.25, dly=0.14, gain=1.0))
    s.track("chops", Channel(hp=150, eqs=[("peak", 3200, -3.0, 1.5), ("high", 9000, 1.0)], sat=0.3,
                             comp=(-20, 3.0, 2, 60), rev=0.22, dly=0.2, gain=1.0))
    s.track("harm", Channel(hp=200, eqs=[("peak", 3000, -3.0, 1.0)], duck=5.0, rev=0.4, width=1.6, gain=-6.0))
    s.track("drums", Channel(hp=250, eqs=[("peak", 4500, -2.5, 1.0)], width=1.2, gain=-5.0))
    s.track("claps", Channel(hp=180, eqs=[("peak", 2500, -1.5, 1.0)], rev=0.15, gain=-3.0))
    s.track("fx", Channel(hp=200, rev=0.5, width=1.3, gain=-4.0))

    def riff(bar, loop_bar, gain_db=0.0, octave=False):
        odd = loop_bar % 2 == 1
        x = g3 if loop_bar in GM_BARS else c4 if loop_bar in C_BARS else d_long
        if odd:
            pat = [(0.5, d_short), (0.75, d_short), (1.5, d_long), (2.5, d_short), (3.0, x), (3.5, d_short)]
        else:
            pat = [(0.0, x), (0.75, d_short), (1.25, d_short), (2.0, d_long), (3.25, d_short), (3.5, d_short)]
        for bt, syl in pat:
            if octave and syl is d_short:
                syl = (kit.resample(syl[0], 2.0), kit.resample(syl[1], 2.0))
            push = rng.normal(0, 0.012)          # +-12 ms-ish in beats at 126: small pushes and drags
            s.hit("chops", syl, bar, bt + push, gain_db=gain_db + rng.normal(0, 1.5))

    # ---- voice memo (bars 1-4)
    s.section("memo", 1)
    s.place("piano_memo", piano, 1, beats=16, fade_in=0.2)
    s.automate("piano_memo", "lp", 1, 5, 1600, 6000, curve=1.3)
    s.place("memo", lyric, 1, beats=16)

    # ---- bloom (bars 5-8)
    s.section("bloom", 5)
    s.place("piano", piano, 5, beats=16, src_beat=16)
    s.automate("piano", "lp", 5, 9, 5000, 16000, curve=1.0)
    s.place("lyric", lyric, 5, beats=16, src_beat=16, gain_db=-1)
    s.place("drums", hats, 5, beats=16, gain_db=-4)
    s.place("drums", shaker, 7, beats=8, gain_db=-4)
    s.place("pbass", pbass, 7, beats=8, src_beat=24)
    s.automate("pbass", "lp", 7, 9, 250, 3000, curve=1.5)
    riff(8, 8, gain_db=-5)
    s.hit("fx", swell, 8, 2.0, gain_db=-2)
    s.automate("piano", "gain", 8, 9, 0, -8, curve=3.0)

    # ---- the drop (bars 9-16): riff hook over kick, piano bass and sub
    s.section("drop", 9)
    s.kick_grid(9, 17)
    for b in range(9, 17):
        for bt in range(4):
            s.hit("kick", kick, b, bt)
    s.place("piano", piano, 9, beats=32, gain_db=-1)
    s.place("pbass", pbass, 9, beats=32)
    s.place("sub", pbass, 9, beats=32, gain_db=4)
    s.place("drums", hats, 9, beats=32)
    s.place("drums", topper, 9, beats=32, gain_db=-3)
    s.place("drums", shaker, 13, beats=16, gain_db=-5)
    s.place("claps", claps, 9, beats=32)
    s.place("harm", harm, 9, beats=24)
    s.place("lyric", lyric, 13, beats=16, src_beat=16, gain_db=-4)
    for i, b in enumerate(range(9, 17)):
        riff(b, i + 1, gain_db=0 if b < 13 else -1.5, octave=(b >= 15))

    # ---- outro (bars 17-20): back to the memo, one riff echo
    s.section("outro", 17)
    s.kick_grid(17, 18, beats=(0,))
    s.hit("kick", kick, 17, 0)
    s.place("piano_memo", piano, 17, beats=16, gain_db=-1, fade_out=2.5)
    s.automate("piano_memo", "lp", 17, 21, 9000, 1500, curve=0.7)
    s.place("memo", lyric, 17, beats=16, gain_db=-1, fade_out=2.0)
    riff(17, 1, gain_db=-9)
    return s


if __name__ == "__main__":
    main(build, NAME, drop=(9, 17), intro=(1, 5), master_db=-14.0, ceiling_dbtp=-1.5, rev_t60=2.0,
         dly_beats=0.75, master_eq=(("low", 220, 0.5, 0), ("high", 9000, 2.0, 0)), glue=(-1.0, 2.0, 30.0, 200.0))
