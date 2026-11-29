#!/usr/bin/env python3
"""The v3 song: sketch C's soft side into sketch A's drop, one song. G minor, 126 BPM, about 50 s.

Bars 1-8   chill: C's "Pressure Drop" piano (down a semitone) far off and filtered, a distant female
           vocal, a shaker; a filtered rolling bass creeps in at bar 5. No kick.
Bars 9-12  build: A's "The Way" piano takes over on its second half (Eb | D/F#, Gm | F, Cm/G, D), the
           kick comes in filtered, long 808 swells, both vocal hooks start, a drum build, a riser and
           one beat of air.
Bars 13-24 drop: kick, an 808 (or a reese) on the progression's half-bar roots with a saturated
           mid-bass an octave up so the line survives a phone speaker, the piano doubled an octave
           down for body, open hats and doubled claps, A's syllable riff plus C's D5 hook.
Bars 25-26 button on G minor.

Bass take: `--bass 808` (Alchemy "unconventional_808" driven hard, plus "Modular Juicy Bass" an
octave up) or `--bass reese` (Alchemy "Hoover Bass" with a clean sine sub).
"""
import sys

import numpy as np

import kit
import loops
from dsp import SR, sine
from mixer import Channel, Song
from sketch_b import main

T = 126
BARS = 26
TURN = 13

# The Way's progression, two chords a bar (roots for the bass), from loops.py's half-bar reading
ROOTS = {1: ("Eb", "F#"), 2: ("G", "D"), 3: ("Eb", "F#"), 4: ("G", "F"),
         5: ("Eb", "F#"), 6: ("G", "F"), 7: ("G", "G"), 8: ("D", "D")}
OCT1 = {"Eb": "Eb1", "F#": "F#1", "G": "G1", "D": "D2", "F": "F1"}
# second-half chord holds a Bb (A#4 chop allowed) on these loop bars
BB_SECOND = {2, 4, 6, 7}


# --sync: where the bass and the played piano push ahead of the grid in the drop.
# (bar, beat the push lands on, how early in beats); the bar-line pushes move the next chord in early.
PUSHES = [(15, 0.0, 0.25), (16, 2.0, 0.25), (19, 0.0, 0.25), (21, 0.0, 0.5), (22, 2.0, 0.25), (23, 0.0, 0.25)]
PIANO_PUSHES = {(15, 0.0), (16, 2.0), (19, 0.0), (21, 0.0), (23, 0.0)}   # bar 22's push is the bass alone
# vocal chops slid a sixteenth: (layer, bar) -> (from beat, to beat); late ones lay back, early ones push
VOX_MOVES = {("riff", 11): (2.5, 2.75), ("riff", 14): (2.0, 2.25), ("riff", 16): (3.5, 3.75),
             ("hook", 18): (1.0, 1.25), ("riff", 20): (2.0, 1.75), ("hook", 22): (2.5, 2.75)}
# ghost claps on offbeat sixteenths, by bar (hand-placed so no two bars match; none on the impact bars)
GHOSTS = {14: (3.75,), 15: (1.75,), 17: (2.75, 3.75), 18: (1.25,), 19: (3.25,), 20: (1.75, 3.75),
          22: (2.75,), 23: (0.75,)}


SYNC_OFF: set = set()    # for A/B checks: parts of --sync to leave out (bass, piano, hats, claps, vox, chill)


def pushed(lp: loops.Loop, beats, pushes, onsets, margin=0.06):
    """Tile `lp` for `beats` beats, then move each push point (beat p, d beats early) ahead: the played
    part runs d early from just before p until the first onset-free gap (within about a beat), where it
    splices back on grid. Where the part is too busy to find one, the chord at p is struck early as a short
    stab instead and still lands on p."""
    spb = lp.spb
    n = int(round(beats * spb))
    idx = np.arange(n) % len(lp.l)
    src_l, src_r = lp.l[idx], lp.r[idx]
    # onsets of the tiled part, in beats
    ons = np.array([o + k * lp.beats for k in range(int(np.ceil(beats / lp.beats)) + 1) for o in onsets])
    out_l, out_r = src_l.copy(), src_r.copy()
    xf = int(0.006 * SR)
    ramp = np.linspace(0, 1, xf)
    for p, d in pushes:
        a = p - d - margin                      # first output beat that plays shifted material
        r = None
        for c in np.arange(p + d + 0.15, p + 1.25, 0.01):
            if not np.any((ons > c - d - 0.04) & (ons < c + 0.03)):
                r = c
                break
        if r is None:                           # the stab: the chord's first d beats, gated, ending before p
            i0, i1, src0 = int(a * spb), int((p - 0.03) * spb), int((p - margin) * spb)
            m = i1 - i0
            env = np.ones(m) * 10 ** (-2 / 20)
            env[:xf] *= ramp
            env[-int(0.015 * SR):] *= np.linspace(1, 0, int(0.015 * SR))
            for orig, src in ((out_l, src_l), (out_r, src_r)):
                keep = np.ones(m)
                keep[:xf], keep[xf:-xf], keep[-xf:] = 1 - ramp, 0, ramp      # duck what was there, then back
                orig[i0:i1] = orig[i0:i1] * keep + src[src0:src0 + m] * env
            continue
        i0, i1, sh = int(a * spb), int((r - d) * spb), int(round(d * spb))
        seg_l, seg_r = src_l[i0 + sh:i1 + sh].copy(), src_r[i0 + sh:i1 + sh].copy()
        for seg, orig in ((seg_l, out_l), (seg_r, out_r)):
            seg[:xf] = orig[i0:i0 + xf] * (1 - ramp) + seg[:xf] * ramp                     # into the shift
            seg[-xf:] = seg[-xf:] * (1 - ramp) + orig[i1 - xf:i1] * ramp                   # back on grid
        out_l[i0:i1], out_r[i0:i1] = seg_l, seg_r
    return loops.Loop(out_l, out_r, beats, lp.tempo, lp.name + "+push")


def build(bass_mode="808", chops=False, sync=False, short=False):
    """short: the 25-second arrangement, bars 21-24 left out so bar 20 (the D) runs into the button."""
    end = 21 if short else 25
    rng = np.random.default_rng(7)
    srng = np.random.default_rng(41)      # --sync's own choices, so the master's jitter draws are unchanged
    s = Song(T, BARS - 4 * short, tail_beats=6)
    L = lambda n, semis=0: loops.load(n, T, semis)  # noqa: E731

    # C's material, down a semitone into G minor
    pd_piano = L("Pressure Drop Piano Chords 01", -1)
    pd_vox1 = L("Pressure Drop Vox 01", -1)
    pd_vox2 = L("Pressure Drop Vox 02", -1)
    echo_bass = L("Echo Octave Bass", -1)
    riser = L("Pressure Drop Riser", -1)
    cym = L("Pressure Drop Cymbals 01")
    fill = L("Pressure Drop Snare Fill")
    # A's material
    piano = L("The Way Piano Progression")
    piano_lo = L("The Way Piano Progression", -12)
    lyric = L("The Way Lyric Main")
    harm = L("The Way Lyric Harmony")
    hats = L("Heavy Conversations Hi-Hat")
    claps = L("Heavy Conversations Claps")
    topper = L("Heavy Conversations Topper 01")
    shaker = L("Cosmic Harmony Shaker")
    # energy
    open_hats = L("Driving Hat Topper")
    claps2 = L("Disco Clap Beat")
    maracas = L("Maracas Topper")
    swell = L("Cymbal Swell")
    boom = L("Deep Space Boomer 01")
    dbuild = L("Solaris Drum Build")
    kick = kit.kick("Heavy Conversations Kick", to_hz=49.0, length=0.40)

    # ---------------------------------------------------------------- channels
    s.track("kick", Channel(hp=0, eqs=[("peak", 52, 2.0, 1.2), ("peak", 320, -3.0, 1.5), ("high", 5000, 2.0)],
                            mono_below=0, gain=-4.0))
    if bass_mode == "808":
        s.track("808", Channel(hp=28, sat=0.9, lp=2400, eqs=[("peak", 200, 2.0, 0.8)], duck=7.0, duck_release=0.09,
                               gain=-10.0))
        s.track("midbass", Channel(hp=90, sat=0.8, lp=3000, eqs=[("peak", 250, 3.0, 0.9), ("peak", 1000, 1.5, 1.0),
                                                                    ("peak", 2800, -3.0, 1.0)],
                                   comp=(-20, 3.0, 5, 80), duck=8.0, duck_release=0.12, gain=-3.0))
    else:
        s.track("sub", Channel(hp=28, lp=110, sat=0.3, duck=8.0, duck_release=0.12, gain=-14.0))
        s.track("reese", Channel(hp=80, sat=0.6, lp=4000, eqs=[("peak", 220, 3.0, 0.9), ("peak", 2800, -3.0, 1.0)],
                                 comp=(-20, 3.0, 5, 90), duck=8.0, duck_release=0.12, width=1.0, gain=-1.0))
    s.track("bass", Channel(hp=40, eqs=[("low", 180, 1.0), ("peak", 900, 1.5, 1.0), ("peak", 3000, -2.0, 1.0)],
                            sat=0.35, comp=(-20, 3.0, 5, 80), duck=10.0, duck_release=0.16, gain=-4.0))
    s.track("pd_piano", Channel(hp=120, eqs=[("low", 300, 1.5), ("peak", 3000, -3.0, 1.2)], sat=0.2,
                                rev=0.3, dly=0.1, width=0.8, gain=3.0))
    s.track("piano", Channel(hp=60, eqs=[("low", 250, 2.0), ("peak", 3000, -2.5, 1.2)], sat=0.25,
                             comp=(-26, 2.0, 15, 160), duck=3.5, rev=0.2, dly=0.05, gain=1.0))
    s.track("piano_lo", Channel(hp=90, lp=550, sat=0.3, duck=6.0, duck_release=0.15, gain=-3.0))
    s.track("vox", Channel(hp=150, eqs=[("peak", 280, 1.0, 1.0), ("peak", 3200, -2.0, 2.0), ("high", 10000, 1.5)],
                           sat=0.2, comp=(-24, 3.0, 4, 80), rev=0.35, dly=0.22, gain=8.0))
    s.track("lyric", Channel(hp=120, eqs=[("peak", 250, 1.0, 1.0), ("peak", 3200, -2.5, 2.0), ("high", 10000, 1.5)],
                             sat=0.2, comp=(-22, 3.0, 4, 80), rev=0.25, dly=0.14, gain=1.0))
    s.track("chops", Channel(hp=150, eqs=[("peak", 3200, -3.0, 1.5), ("high", 9000, 1.0)], sat=0.3,
                             comp=(-20, 3.0, 2, 60), rev=0.22, dly=0.2, gain=1.0))
    s.track("hook", Channel(hp=200, eqs=[("peak", 3200, -2.5, 1.5)], sat=0.3, comp=(-22, 3.0, 2, 60), rev=0.15,
                            dly=0.15, gain=12.0, width=1.1))
    s.track("harm", Channel(hp=200, eqs=[("peak", 3000, -3.0, 1.0)], duck=5.0, rev=0.4, width=1.6, gain=-6.0))
    s.track("drums", Channel(hp=250, eqs=[("peak", 4500, -2.5, 1.0)], width=1.2, gain=-5.0))
    s.track("open_hats", Channel(hp=400, eqs=[("peak", 5000, -2.5, 1.0), ("high", 10000, 1.0)], width=1.3,
                                 duck=3.0, gain=-3.0))
    s.track("claps", Channel(hp=180, eqs=[("peak", 2500, -1.5, 1.0)], rev=0.18, gain=1.0))
    s.track("fx", Channel(hp=180, rev=0.3, width=1.3, gain=-6.0))
    if chops:
        s.track("chordchops", Channel(hp=380, lp=7000, eqs=[("peak", 3000, -2.5, 1.0)], sat=0.2, duck=8.0,
                                      duck_release=0.12, width=1.5, rev=0.12, dly=0.08, gain=7.0))

    # ---------------------------------------------------------------- bass writers
    x808 = kit.sample("Drums/Single Samples/unconventional_808.caf")
    xmid = kit.sample("Bass/Single Samples/Modular Juicy Bass C1.wav")
    xree = kit.sample("Bass/Single Samples/Hoover Bass C1.wav")

    def bass_note(bar, beat, name, beats, gain_db=0.0, octave_pop=False, sub_db=0.0, dip_at=None):
        f = kit.hz(OCT1[name])
        if octave_pop:
            f *= 2
        dur = beats * 60.0 / T
        env = 1.0
        if dip_at is not None:      # a tied (pushed) note gets pulled down hard where the kick lands
            t = np.arange(int(dur * SR)) / SR - dip_at * 60.0 / T
            env = 1 - (1 - 10 ** (-9 / 20)) * np.where(t < 0, np.clip(1 + t / 0.006, 0, 1), np.exp(-t / 0.07))
        if bass_mode == "808":
            s.hit("808", kit.note(x808, 50.5, f, dur, release=0.04) * env, bar, beat, gain_db=gain_db + sub_db)
            s.hit("midbass", kit.note(xmid, 65.2, 2 * f, dur, release=0.04) * env, bar, beat, gain_db=gain_db)
        else:
            n = int(dur * SR)
            sub = sine(np.full(n, f), n) * np.minimum(1, np.linspace(0, dur / 0.005, n))
            sub[-int(0.03 * SR):] *= np.linspace(1, 0, int(0.03 * SR))
            s.hit("sub", sub, bar, beat, gain_db=gain_db + sub_db)
            s.hit("reese", kit.note(xree, 64.5, 2 * f, dur, release=0.05), bar, beat, gain_db=gain_db)

    on = lambda part: sync and part not in SYNC_OFF  # noqa: E731
    push_at = {(b, bt): d for b, bt, d in PUSHES if b < end} if on("bass") else {}

    def bass_bar(bar, loop_bar, gain_db=0.0):
        n1, n2 = ROOTS[loop_bar]
        p0, p2, p4 = push_at.get((bar, 0.0), 0), push_at.get((bar, 2.0), 0), push_at.get((bar + 1, 0.0), 0)
        # a pushed note is already sounding when the kick lands: its sub sits lower so the downbeat stays clean,
        # and the mid-bass an octave up carries the push
        bass_note(bar, -p0, n1, 1.4 + p0, gain_db - 1.0 * bool(p0), sub_db=-3.0 * bool(p0), dip_at=p0 or None)
        bass_note(bar, 1.5, n1, 0.45 if not p2 else 0.5 - p2 - 0.03, gain_db - 2)
        bass_note(bar, 2.0 - p2, n2, 1.2 + p2, gain_db - 1.0 * bool(p2), sub_db=-3.0 * bool(p2), dip_at=p2 or None)
        if p4 < 0.5:    # the pop gives way to an eighth push, shortens under a sixteenth one
            bass_note(bar, 3.5, n2, 0.45 if not p4 else 0.5 - p4 - 0.03, gain_db - 2, octave_pop=True)

    # ---------------------------------------------------------------- vocal writers
    d_short = kit.cut(lyric, 2.27, 0.24, fade_out=0.015)
    d_long = kit.cut(lyric, 7.90, 0.80, fade_out=0.04)
    g3 = kit.cut(lyric, 6.66, 0.45, fade_out=0.03)
    c4 = kit.cut(lyric, 10.92, 0.45, fade_out=0.03)
    d5 = kit.cut(pd_vox2, 2.21, 0.26, fade_out=0.02)
    d5b = kit.cut(pd_vox2, 3.22, 0.24, fade_out=0.02)
    bb4 = kit.cut(pd_vox2, 7.70, 0.23, fade_out=0.02)

    def offgrid(pat, layer, bar):
        """--sync: the few chops VOX_MOVES slides a sixteenth off their spot."""
        mv = VOX_MOVES.get((layer, bar)) if on("vox") else None
        return [(mv[1] if mv and bt == mv[0] else bt, syl) for bt, syl in pat]

    def riff(bar, loop_bar, gain_db=0.0, octave=False):
        if loop_bar % 2 == 1:
            x = c4 if loop_bar in (1, 3, 5, 7) else d_long
            pat = [(0.5, d_short), (0.75, d_short), (1.5, d_long), (2.5, d_short), (3.0, x), (3.5, d_short)]
        else:
            x = g3 if loop_bar in (2, 4, 6) else d_long
            pat = [(0.0, x), (0.75, d_short), (1.25, d_short), (2.0, d_long), (3.25, d_short), (3.5, d_short)]
        pat = offgrid(pat, "riff", bar)
        for bt, syl in pat:
            if octave and syl is d_short:
                syl = (kit.resample(syl[0], 2.0), kit.resample(syl[1], 2.0))
            s.hit("chops", syl, bar, bt + rng.normal(0, 0.012), gain_db=gain_db + rng.normal(0, 1.5))

    def hook(bar, loop_bar, gain_db=0.0):
        third = bb4 if loop_bar in BB_SECOND else d5
        pat = [(0.5, d5), (1.0, d5b), (1.5, d5), (1.75, d5b), (2.5, d5), (3.0, third), (3.5, d5), (3.75, d5b)]
        pat = offgrid(pat, "hook", bar)
        for bt, syl in pat:
            s.hit("hook", syl, bar, bt + rng.normal(0, 0.01), gain_db=gain_db + rng.normal(0, 1.2))

    def kicks(bar0, bar1, gain_db=0.0, skip_last=False):
        for b in range(bar0, bar1):
            for bt in range(4):
                if skip_last and b == bar1 - 1 and bt == 3:
                    continue
                s.kicks.append(s.at(b, bt))
                s.hit("kick", kick, b, bt, gain_db=gain_db)

    # ================================================================ 1-8: chill
    s.section("chill", 1)
    s.place("pd_piano", pd_piano, 1, beats=32, fade_in=1.5)
    s.automate("pd_piano", "lp", 1, 9, 700, 5000, curve=1.4)
    if on("chill"):    # sung, not quantised: the first phrase leans in a sixteenth early, the answer lays back one
        s.place("vox", pd_vox1, 2, beats=4, beat=3.75, gain_db=-1)
        s.place("vox", pd_vox1, 4, beats=4, src_beat=4, beat=0.25, gain_db=-1, fade_out=0.05)
    else:
        s.place("vox", pd_vox1, 3, beats=8, gain_db=-1)
    s.automate("vox", "lp", 1, 9, 1800, 7000)
    s.place("drums", maracas, 5, beats=16, gain_db=-3)
    s.place("bass", echo_bass, 5, beats=16, gain_db=-8)
    s.automate("bass", "lp", 5, 9, 160, 500, curve=1.2)
    s.place("vox", pd_vox2, 7, beats=8 - 0.5 * on("chill"), beat=0.5 * on("chill"), gain_db=-8)

    # ================================================================ 9-12: build
    s.section("build", 9)
    s.place("piano", piano, 9, beats=16, src_beat=16, gain_db=-3)
    s.automate("piano", "lp", 9, 13, 1500, 14000, curve=1.6)
    s.place("pd_piano", pd_piano, 9, beats=4, gain_db=-4, fade_out=1.0)
    kicks(9, 13, gain_db=-7, skip_last=True)
    s.automate("kick", "hp", 9, 13, 220, 40, curve=0.6)
    for i, b in enumerate(range(9, 13)):
        lb = 5 + i
        n1, n2 = ROOTS[lb]
        early = 0.5 if on("bass") and b == 11 else 0.0             # --sync: the swell into bar 11 comes an eighth early
        bass_note(b, -early, n1, 1.9 + early, gain_db=-9 + 2 * i)
        bass_note(b, 2.0, n2, (1.45 if on("bass") and b == 10 else 1.9) if b < 12 else 1.4, gain_db=-9 + 2 * i)
    s.place("drums", hats, 9, beats=16, gain_db=-6)
    s.place("drums", dbuild, 11, beats=8, src_beat=8, gain_db=-1)
    s.place("drums", fill, 12, beats=3.5, gain_db=-1)
    s.place("fx", riser, 9, beats=16, src_beat=16, gain_db=0)
    s.place("fx", swell, 9, beats=16, src_beat=4, gain_db=-1)
    riff(11, 7, gain_db=-7)
    riff(12, 8, gain_db=-5)
    hook(12, 8, gain_db=-6)
    s.place("vox", pd_vox2, 9, beats=12, gain_db=-5)
    # one beat of air: pull the piano out on bar 12 beat 4
    s.automate("piano", "gain", 12, 13, 0, -14, curve=4.0)

    # ================================================================ 13-24: drop
    s.section("drop", TURN)
    kicks(13, end)
    nb = (end - TURN) * 4
    s.place("fx", boom, 13, beats=8)
    s.place("fx", cym, 13, beats=8, gain_db=2)
    if not short:
        s.place("fx", cym, 21, beats=8, gain_db=0)
    if on("piano"):
        pts = [((b - TURN) * 4 + bt, d) for b, bt, d in PUSHES if (b, bt) in PIANO_PUSHES and b < end]
        ons = [o / piano.spb for o in loops.onsets(piano.mono())]
        s.place("piano", pushed(piano, nb, pts, ons), 13)
        s.place("piano_lo", pushed(piano_lo, nb, pts, ons), 13)
    else:
        s.place("piano", piano, 13, beats=nb)
        s.place("piano_lo", piano_lo, 13, beats=nb)
    for i, b in enumerate(range(13, end)):
        bass_bar(b, i % 8 + 1)
    s.place("drums", hats, 13, beats=nb)
    s.place("drums", topper, 13, beats=nb, gain_db=-3)
    s.place("drums", shaker, 17, beats=nb - 16, gain_db=-5)
    s.place("open_hats", open_hats, 13, beats=nb)
    s.place("claps", claps, 13, beats=nb)
    s.place("claps", claps2, 17, beats=nb - 16, gain_db=-4)
    s.place("harm", harm, 13, beats=24)
    if not short:
        s.place("lyric", lyric, 21, beats=16, gain_db=-5)
    for i, b in enumerate(range(13, end)):
        lb = i % 8 + 1
        riff(b, lb, gain_db=0 if b < 21 else -1.5, octave=(b >= 23))
        if b >= 17:
            hook(b, lb, gain_db=-2 if b < 21 else 0)
    s.place("drums", fill, end - 1, beats=4, gain_db=-3)
    if on("hats"):
        # hats: a few sixteenth offbeats accented where the open-hat loop leaves room (its own accents sit on
        # 0.75, 1.25, 2.75, 3.25), mostly the "a" leaning into beat 2 and the bar line; never the same twice
        hat = kit.cut(hats, 0.5, 0.25, fade_in=0.0005, fade_out=0.03)
        last = None
        for b in range(TURN, end - 1):
            while True:
                k = int(srng.choice([1, 2, 2, 3]))
                pos = tuple(sorted(srng.choice([0.25, 1.75, 2.25, 3.75], k, replace=False, p=[.15, .35, .15, .35])))
                if pos != last:
                    break
            last = pos
            for bt in pos:
                s.hit("drums", hat, b, bt, gain_db=-8 + srng.normal(0, 1.5))
    if on("claps"):
        clap = kit.cut(claps, 1.0, 0.5, fade_in=0.0005, fade_out=0.05)
        for b, beats_ in ((b, v) for b, v in GHOSTS.items() if b < end - 1):
            for bt in beats_:
                s.hit("claps", clap, b, bt, gain_db=-13 + srng.normal(0, 1.0))

    if chops:
        # chord chops: the progression an octave up, gated into eighth-note triplets (12 a bar)
        hi = L("The Way Piano Progression", 12)
        src = hi.slice(16, 32)              # bars 17-24 are loop bars 5-8, 1-4
        step = s.spb / 3.0
        gate = np.zeros(len(src.l))
        crng = np.random.default_rng(23)
        base = (-6.0, -1.0, -2.5)           # on the beat (under the kick) quieter; the lift is on the offbeats
        for i in range(32 * 3):
            bar_i, beat_i, pos = i // 12, (i // 3) % 4, i % 3
            if bar_i % 2 == 1 and beat_i == 3:
                continue                    # breathe on the last beat of every other bar
            if crng.random() < 0.14:
                continue                    # a few random gaps
            vel = base[pos] + crng.normal(0, 1.5) + (-6 + 6 * min(1, i / 12) if bar_i == 0 else 0)
            a = int(round(i * step))
            n = int(step * 0.8)
            t = np.arange(n) / SR
            env = np.exp(-t / 0.045) * np.minimum(1, t / 0.0015)
            env[-int(0.004 * SR):] *= np.linspace(1, 0, int(0.004 * SR))
            gate[a:a + n] = np.maximum(gate[a:a + n], env[:len(gate[a:a + n])] * 10 ** (vel / 20))
        s.place("chordchops", loops.Loop(src.l * gate, src.r * gate, 32, T, "chordchops"), 17, beats=32)

    # ================================================================ 25-26: button on G minor
    s.section("end", end)
    s.kicks.append(s.at(end))
    s.hit("kick", kick, end, 0)
    if not (chops or sync):   # the approved master's button, kept exactly
        bass_note(end, 0.0, "G", 2.5)
        s.place("piano", piano, end, beats=4, src_beat=4, fade_out=1.5)
        s.place("fx", cym, end, beats=8, gain_db=-2, fade_out=2.0)
        s.hit("hook", d5, end, 0.0)
        s.place("harm", harm, end, beats=4, src_beat=4, gain_db=-3, fade_out=1.5)
    else:           # the once-over: let the button ring out instead of stopping
        f = kit.hz("G1")
        dur = 4.5 * 60.0 / T
        tail = np.exp(-np.arange(int(dur * SR)) / SR / 0.9)
        s.hit("808", kit.note(x808, 50.5, f, dur, release=0.3) * tail, end, 0.0)
        s.hit("midbass", kit.note(xmid, 65.2, 2 * f, dur, release=0.3) * tail, end, 0.0)
        s.place("piano", piano, end, beats=7, src_beat=4, fade_out=3.0)
        s.place("fx", cym, end, beats=8, gain_db=-2, fade_out=3.2)
        s.hit("hook", d5, end, 0.0)
        s.place("harm", harm, end, beats=6, src_beat=4, gain_db=-3, fade_out=2.5)
    return s


STEM_GROUPS = {
    "kick": ["kick"],
    "bass": ["808", "midbass", "sub", "reese", "bass"],
    "drums": ["drums", "open_hats", "claps"],
    "keys": ["piano", "piano_lo", "pd_piano"],
    "chord-chops": ["chordchops"],
    "vocals": ["vox", "lyric", "harm"],
    "vocal-chops": ["chops", "hook"],
    "fx": ["fx"],
    "reverb-delay": ["_reverb", "_delay"],
}
MIX = dict(master_db=-14.0, ceiling_dbtp=-1.5, rev_t60=2.0, dly_beats=0.75,
           master_eq=(("low", 220, 0.5, 0), ("high", 9000, 1.5, 0)), glue=(-1.0, 2.0, 30.0, 200.0))


if __name__ == "__main__":
    from mixer import report, stem_table
    args = sys.argv
    mode = args[args.index("--bass") + 1] if "--bass" in args else "808"
    chops, sync = "--chops" in args, "--sync" in args
    name = f"starhop-v3-{mode}" + ("-chops" if chops else "") + ("-sync" if sync else "")
    social = int(args[args.index("--social") + 1]) if "--social" in args else None   # start bar of the short cut
    out_dir = args[args.index("--out") + 1] if "--out" in args else None
    short = "--short" in args
    if short:   # same master gain as the full take, so the short version's mix level matches it exactly
        full = build(mode, chops=chops, sync=sync)
        full.mix(**MIX)
        s = build(mode, chops=chops, sync=sync, short=True)
        s.mix(**MIX, fixed_gain_db=full.gain_db)
        del full
    else:
        s = build(mode, chops=chops, sync=sync)
        s.mix(**MIX)
    for k, v in report(s).items():
        print(f"{k}: {v}")
    print("drop stems:", stem_table(s, 13, 21 if short else 25))
    if social:
        s.crop(social)
        name = "starhop-v3-social" + ("-25" if short else "")
        print(f"social cut from bar {social}: {len(s.l) / SR:.2f} s, drop at {(TURN - social) * 4 * 60 / T:.2f} s")
    if out_dir:
        s.write(f"{out_dir}/{name}.m4a", "/Users/nichris/Desktop/Starhop/build/music/v3/scratch")
        print("wrote", f"{out_dir}/{name}.m4a")
    if "--stems" in args:
        err = s.write_stems(f"/Users/nichris/Desktop/Starhop/build/music/v3/stems/{name}", STEM_GROUPS)
        print(f"stems written; sum vs master max error {err:.1f} dBFS")
    if "--keep-cache" not in args:
        loops.clear_cache()
