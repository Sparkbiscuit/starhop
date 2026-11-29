"""The two songs, written out note by note, and the echo out that joins them.

Say It Slower: 112 BPM, A flat major, I vi IV V (Ab Fm Db Eb), one chord a bar. A round electric
piano, finger snaps on 2 and 4, a soft kick, a plucked bass, a whistled lead, a warm pad underneath.
Cherry Lights: 124 BPM, E flat major, I V vi IV (Eb Bb Cm Ab). Four on the floor, clap on 2 and 4,
open hats on the offbeats, an octave bass, a supersaw pad pumping off the kick, chord stabs, a pluck
lead with a two-bar hook.

Both melodies and every chord voicing here were written for Starhop; none quotes another song.
"""
from __future__ import annotations

import numpy as np

import instruments as ins
from dsp import SR, Bus, chorus, make_ir, pingpong, reverb, sidechain_env, svf, widen

STEMS = ["drums", "bass", "keys", "lead", "echo-fx"]


class Grid:
    def __init__(self, bpm, offset=0.0):
        self.bpm = bpm
        self.beat = 60.0 / bpm
        self.bar = 4 * self.beat
        self.offset = offset

    def t(self, bar, beat=0.0):
        """Seconds from sample 0 of the piece. bar is 1-based, beat 0-based (may be fractional)."""
        return self.offset + ((bar - 1) * 4 + beat) * self.beat

    def s(self, bar, beat=0.0):
        return int(round(self.t(bar, beat) * SR))

    def secs(self, beats):
        return beats * self.beat


def new_stems(n):
    return {k: Bus(n) for k in STEMS}


# ======================================================================== Say It Slower

SIS_BPM = 112
SIS_CHORDS = ["Ab", "Fm", "Db", "Eb"]

# Right-hand voicings, voice-led: Abmaj9 (rootless), Fm7, Dbmaj7, Eb with a sus4 that resolves.
SIS_VOICING = {
    "Ab": [60, 63, 67, 70],
    "Fm": [60, 63, 65, 68],
    "Db": [60, 65, 68, 73],
    "Eb": [58, 63, 67, 70],
    "Ebsus": [58, 63, 68, 70],
}
SIS_LH = {"Ab": 44, "Fm": 41, "Db": 49, "Eb": 51}
SIS_PAD = {"Ab": [56, 60, 63, 67], "Fm": [53, 60, 63, 68], "Db": [53, 61, 65, 68], "Eb": [55, 58, 63, 67]}

# Bass, per chord: (sixteenth, midi, length in sixteenths, velocity). Locks to the kick on 1, the
# "and" of 2 and 3, then walks to the next root.
SIS_BASS = {
    "Ab": [(0, 32, 5, 1.0), (6, 32, 2, 0.72), (8, 39, 3, 0.85), (11, 44, 2, 0.55), (14, 31, 2, 0.66)],
    "Fm": [(0, 29, 5, 1.0), (6, 29, 2, 0.72), (8, 36, 3, 0.85), (11, 41, 2, 0.55), (14, 36, 2, 0.66)],
    "Db": [(0, 37, 5, 1.0), (6, 37, 2, 0.72), (8, 44, 3, 0.85), (11, 49, 2, 0.55), (14, 37, 2, 0.66)],
    "Eb": [(0, 39, 5, 1.0), (6, 39, 2, 0.72), (8, 46, 3, 0.85), (11, 43, 2, 0.55), (14, 34, 2, 0.66)],
}

# The whistle. (beat in bar, midi, length in beats, velocity). The hook is bar "hook": a rising
# Eb-Ab-C, then a step down. The last line ends with three short notes from beat 3, the ones
# thrown into the echo.
SIS_LEAD = {
    "pickup": [(1.5, 70, 0.45, 0.75), (2.0, 75, 0.45, 0.85), (2.5, 77, 0.45, 0.85), (3.0, 79, 0.95, 0.9)],
    "hook": [(0.0, 75, 0.48, 0.85), (0.5, 80, 0.48, 0.9), (1.0, 84, 1.3, 1.0), (2.5, 82, 0.45, 0.85), (3.0, 80, 0.95, 0.9)],
    "answer": [(0.0, 77, 0.48, 0.85), (0.5, 80, 0.48, 0.9), (1.0, 84, 1.3, 1.0), (2.5, 79, 0.45, 0.85), (3.0, 77, 0.95, 0.9)],
    "turn": [(0.0, 77, 0.48, 0.85), (0.5, 80, 0.48, 0.9), (1.0, 85, 0.95, 1.0), (2.0, 84, 0.45, 0.85),
             (2.5, 80, 0.45, 0.85), (3.0, 82, 0.22, 0.8), (3.25, 84, 0.22, 0.8), (3.5, 82, 0.45, 0.85)],
    "last_fm": [(0.0, 77, 0.48, 0.85), (0.5, 80, 0.48, 0.9), (1.0, 84, 0.9, 1.0),
                (2.0, 79, 0.4, 0.95), (2.5, 77, 0.4, 0.9), (3.0, 75, 0.45, 0.95)],
    "last_eb": [(0.0, 79, 0.48, 0.85), (0.5, 82, 0.48, 0.9), (1.0, 87, 0.9, 1.0),
                (2.0, 82, 0.4, 0.95), (2.5, 79, 0.4, 0.9), (3.0, 75, 0.45, 0.95)],
}

SIS_PLANS = {
    # bar -> what plays. keys_filter: (start_hz, end_hz) across the bar.
    "preview": {
        "bars": 6,
        "snaps_from": 2, "kick_from": 3, "shaker_from": 4, "pad_from": 3,
        "lead": {4: "pickup", 5: "hook", 6: "last_fm"},
        "filter": {1: (420, 6000)},
        "fill_bar": None,
    },
    "trailer": {
        "bars": 8,
        "snaps_from": 3, "kick_from": 4, "shaker_from": 5, "pad_from": 4,
        "lead": {5: "hook", 6: "answer", 7: "turn", 8: "last_eb"},
        "filter": {1: (420, 900), 2: (900, 6000)},
        "fill_bar": 7,
    },
}


def say_it_slower(cut, n, rng):
    """Renders Say It Slower's part of a cut into stems (n samples long). Returns (stems, info)."""
    plan = SIS_PLANS[cut]
    g = Grid(SIS_BPM)
    bars = plan["bars"]
    echo_bar = bars
    cut_s = g.s(echo_bar, 3.5)          # beat 4's "and": the dry song stops dead here
    send_s = g.s(echo_bar, 2.0)         # beat 3: the lead goes into the delay
    six = g.beat / 4
    st = new_stems(n)
    kicks = []

    def before_cut(bar, beat):
        return bar < echo_bar or beat < 3.5 - 1e-9

    # ---------------- keys: electric piano, comping "1, and of 2, 4", chords rolled up
    ep = Bus(n)
    for bar in range(1, bars + 1):
        ch = SIS_CHORDS[(bar - 1) % 4]
        soft = 0.72 if bar < plan["kick_from"] else 1.0
        hits = [(0.0, 1.45, 0.78), (1.5, 1.0, 0.56), (3.0, 0.95, 0.62)]
        for beat, length, vel in hits:
            if not before_cut(bar, beat):
                continue
            vname = ch
            if ch == "Eb":
                vname = "Ebsus" if beat < 2 else "Eb"
            voicing = SIS_VOICING[vname]
            for k, m in enumerate(voicing):
                v = vel * soft * rng.uniform(0.9, 1.05) * (0.92 + 0.04 * k)
                s = g.s(bar, beat) + (int((k * 0.009 + rng.uniform(0, 0.003)) * SR) if k else 0)  # bottom note on the beat
                ep.add(s, ins.ep_note(m, v, g.secs(length), rng), pan=-0.25 + 0.17 * k)
            if beat == 0.0 and bar < plan["kick_from"]:
                # the left hand's root, until the bass takes it over
                ep.add(g.s(bar, 0), ins.ep_note(SIS_LH[ch], 0.62 * soft, g.secs(3.6), rng), pan=-0.1)
    # chorus and a slow stereo tremolo, a cycle every two beats
    t = np.arange(n) / SR
    cl = chorus(ep.l, 0.45, 2.2, 8.0, 0.0)
    cr = chorus(ep.r, 0.45, 2.2, 8.0, 1.7)
    ep.l = 0.72 * ep.l + 0.38 * cl
    ep.r = 0.72 * ep.r + 0.38 * cr
    trem = 0.22 * np.sin(2 * np.pi * t / (2 * g.beat))
    ep.l *= 1 + trem
    ep.r *= 1 - trem
    # the slow filter opening at the top
    cut_curve = np.full(n, 9000.0)
    for bar, (a, b) in plan["filter"].items():
        s0, s1 = g.s(bar), g.s(bar + 1)
        x = np.linspace(0, 1, s1 - s0)
        cut_curve[s0:s1] = a * (b / a) ** (x ** 1.4)
    last_f = max(plan["filter"])
    s_after = g.s(last_f + 1)
    cut_curve[s_after:s_after + int(0.5 * SR)] = np.linspace(plan["filter"][last_f][1], 9000, int(0.5 * SR))
    ep.l = svf(ep.l, cut_curve, 0.12, "lp")
    ep.r = svf(ep.r, cut_curve, 0.12, "lp")
    # the keys carry the intro alone, so they sit a little higher until the groove arrives
    lift = np.ones(n)
    a, b = g.s(plan["snaps_from"]), g.s(plan["kick_from"])
    lift[:a] = 10 ** (4.0 / 20)
    lift[a:b] = 10 ** (2.5 / 20)
    c = np.concatenate([[0.0], np.cumsum(lift)])
    w = 4800  # a 100 ms glide between the levels
    idx = np.clip(np.arange(n) - w // 2, 0, n - w)
    lift = (c[idx + w] - c[idx]) / w
    ep.gain_curve(lift)
    st["keys"].mix(ep, 0.55)

    # ---------------- warm pad under the keys once the groove is in
    pad = Bus(n)
    for bar in range(plan["pad_from"], bars + 1):
        ch = SIS_CHORDS[(bar - 1) % 4]
        dur = g.bar if bar < echo_bar else g.secs(3.5)
        lfo = 1100 + 450 * np.sin(2 * np.pi * (np.arange(int((dur + 1.0) * SR)) / SR + g.t(bar)) / (4 * g.bar))
        l, r = ins.supersaw(SIS_PAD[ch], dur, rng, voices=5, detune=0.11, attack=0.25, release=0.5,
                            cutoff=lfo, res=0.1, spread=0.9)
        fade_in = 0.55 if bar == plan["pad_from"] else 1.0
        pad.add(g.s(bar), (l, r), gain=fade_in)
    pad.apply(lambda x: svf(x, 160, 0.0, "hp"))
    st["keys"].mix(pad, 0.16)

    # ---------------- drums
    hall = make_ir(t60=2.2, predelay=0.03, seed=5, size=1.2, damp=1.3)
    drums = Bus(n)
    snaps = Bus(n)
    kick_bus = Bus(n)
    for bar in range(1, bars + 1):
        if bar >= plan["snaps_from"]:
            for beat in (1.0, 3.0):
                if before_cut(bar, beat):
                    sig, pre = ins.snap(rng.uniform(0.85, 1.0), rng)
                    drums.add(g.s(bar, beat) - pre + int(0.004 * SR), sig, pan=0.05, gain=1.15)
                    snaps.add(g.s(bar, beat) - pre + int(0.004 * SR), sig, pan=0.05, gain=1.15)
        if bar >= plan["kick_from"]:
            for beat, vel in ((0.0, 1.0), (1.5, 0.55), (2.0, 0.86)):
                if before_cut(bar, beat):
                    s = g.s(bar, beat)
                    kick_bus.add(s, ins.kick_soft(vel))
                    kicks.append(s)
        if bar >= plan["shaker_from"]:
            for k in range(16):
                beat = k * 0.25
                if not before_cut(bar, beat):
                    continue
                swing = 0.07 * 2 * six if k % 2 == 1 else 0.0
                accent = [0.55, 0.3, 0.85, 0.35][k % 4]
                v = accent * rng.uniform(0.8, 1.1)
                s = g.s(bar, beat) + int((swing + rng.uniform(-0.002, 0.002)) * SR)
                drums.add(s, ins.shaker(v, rng), pan=0.35, gain=0.3)
        if bar + 1 in (plan["kick_from"], plan["shaker_from"]) and bar + 1 <= bars:
            # into the next section: a snap pickup on 4 and its "and", a soft kick on the "a"
            for beat, vel in ((3.0, 0.5), (3.5, 0.7)):
                sig, pre = ins.snap(vel, rng)
                drums.add(g.s(bar, beat) - pre, sig, pan=-0.1, gain=0.6)
            if bar + 1 == plan["kick_from"]:
                kick_bus.add(g.s(bar, 3.75), ins.kick_soft(0.5))
                kicks.append(g.s(bar, 3.75))
        if plan["fill_bar"] == bar:
            # beat 4: two soft kicks, a snap flam and a shaker run into the last line
            for beat, vel in ((3.5, 0.6), (3.75, 0.75)):
                s = g.s(bar, beat)
                kick_bus.add(s, ins.kick_soft(vel))
                kicks.append(s)
            for beat, vel in ((3.25, 0.45), (3.5, 0.6), (3.75, 0.8)):
                sig, pre = ins.snap(vel, rng)
                drums.add(g.s(bar, beat) - pre, sig, pan=-0.15 + 0.15 * (beat - 3.25) * 4, gain=0.42)
            for k in range(8):
                beat = 3.0 + k * 0.125
                drums.add(g.s(bar, beat), ins.shaker(0.4 + 0.08 * k, rng), pan=0.35, gain=0.16)
    drums.mix(kick_bus, 0.85)
    room = make_ir(t60=0.9, predelay=0.012, seed=21, size=0.6, early=0.8)
    drum_verb = reverb(drums, room)
    st["drums"].mix(drums, 1.0)
    st["drums"].mix(drum_verb, 0.12)
    st["drums"].mix(reverb(snaps, hall, hp=500), 0.16)
    # a soft swell of noise into the bar where the kick and bass arrive
    sw_l, sw_r = ins.riser(rng, g.secs(2), 300, 5000, 1.0)
    st["echo-fx"].add(g.s(plan["kick_from"] - 1, 2.0), (sw_l, sw_r), gain=0.05)

    # ---------------- bass
    bass = Bus(n)
    for bar in range(plan["kick_from"], bars + 1):
        ch = SIS_CHORDS[(bar - 1) % 4]
        for six_i, m, ln, vel in SIS_BASS[ch]:
            beat = six_i / 4
            if not before_cut(bar, beat):
                continue
            bass.add(g.s(bar, beat), ins.pluck_bass(m, vel, ln * six * 0.92, rng))
    st["bass"].mix(bass, 0.5)

    # ---------------- lead: the whistle
    notes = []
    for bar, phrase in plan["lead"].items():
        for beat, m, ln, vel in SIS_LEAD[phrase]:
            notes.append((g.s(bar, beat), m, int(g.secs(ln) * SR), vel))
    lead_dry = ins.whistle(notes, n, rng)
    lead = Bus(n)
    lead.add(0, lead_dry)
    lead_verb = reverb(lead, hall, mono_in=True)
    # a soft stereo slap so it isn't pinned to the centre
    sl, sr_ = pingpong(lead.l, lead.r, g.beat * 0.75 * SR, 0.18, lp=3500, hp=300)
    st["lead"].mix(lead, 0.42)
    st["lead"].mix(lead_verb, 0.11)
    st["lead"].l += sl * 0.05
    st["lead"].r += sr_ * 0.05

    # keys and pad share a little of the hall
    keys_verb = reverb(st["keys"], hall)
    st["keys"].mix(keys_verb, 0.18)

    # ---------------- stop dead on beat 4's "and" (a 3 ms fade so it doesn't click)
    gate = np.ones(n)
    f = int(0.003 * SR)
    gate[cut_s:cut_s + f] = np.cos(np.linspace(0, np.pi / 2, f)) ** 2
    gate[cut_s + f:] = 0.0
    for k in ("drums", "bass", "keys", "lead"):
        st[k].gain_curve(gate)

    # ---------------- the echo: from beat 3 the dry lead feeds a ping-pong delay, half a beat
    send = np.zeros(n)
    ramp = int(0.004 * SR)
    send[send_s:] = 1.0
    send[send_s:send_s + ramp] = np.linspace(0, 1, ramp)
    send[cut_s:] = 0.0   # nothing dry is left to feed it after the cut
    delay_samples = g.beat / 2 * SR
    el, er = pingpong(lead_dry * send * 0.42, lead_dry * send * 0.42, delay_samples, 0.55)
    info = {
        "grid": g, "bars": bars, "cut_s": cut_s, "send_s": send_s, "kicks": kicks,
        "kick_bus": kick_bus, "delay_samples": delay_samples, "echo": (el, er),
        "lead_dry": lead_dry,
    }
    return st, info


# ======================================================================== Cherry Lights

CL_BPM = 124
CL_CHORDS = ["Eb", "Bb", "Cm", "Ab"]
CL_ROOT = {"Eb": 39, "Bb": 34, "Cm": 36, "Ab": 32}
# Voice-led pad: Eb, Bb, Cm, Abmaj7, each moving by step.
CL_PAD = {"Eb": [55, 58, 63, 67], "Bb": [53, 58, 62, 65], "Cm": [55, 60, 63, 67], "Ab": [56, 60, 63, 67]}
CL_STAB = {"Eb": [63, 67, 70, 75], "Bb": [62, 65, 70, 74], "Cm": [63, 67, 72, 75], "Ab": [63, 68, 72, 75]}
# The hook, two bars: (sixteenth, midi, length in sixteenths, velocity).
HOOK_A1 = [(0, 79, 2, 1.0), (3, 82, 2, 0.85), (6, 87, 2, 0.95), (9, 82, 2, 0.8), (12, 84, 1.5, 0.9), (14, 82, 2, 0.85)]
HOOK_A2 = [(0, 77, 2, 0.95), (3, 79, 2, 0.85), (6, 77, 1.5, 0.85), (8, 74, 4, 0.9), (14, 75, 1.5, 0.7)]
HOOK_B2 = [(0, 79, 2, 0.95), (3, 80, 2, 0.85), (6, 79, 1.5, 0.85), (8, 75, 4, 0.9), (14, 77, 1.5, 0.7)]

CL_PLANS = {
    "preview": {
        "bars": 8,
        "hook_bars": [1, 2, 3, 4, 5, 6, 7],
        "lead_until": {7: 2.0},            # bar 7: the hook stops at beat 3 for the roll
        "accents": [2, 4, 6, 7],           # the caption changes (preview bars 8, 10, 12, 13)
        "roll": (7, 2.0, 4.0),             # bar, from beat, to beat
        "build": None,
        "octave_up": [],
        "arp_bars": [3, 4, 5, 6],
        "crash_bars": [1],
    },
    "trailer": {
        "bars": 16,
        "hook_bars": list(range(1, 15)),
        "lead_until": {},
        "accents": [3, 5, 7, 9, 11, 13, 15],
        "roll": (15, 0.0, 4.0),
        "build": 15,
        "octave_up": [9, 10, 11, 12],
        "arp_bars": [5, 6, 7, 8, 9, 10, 11, 12, 13, 14],
        "crash_bars": [1, 9],
    },
}


def cherry_lights(cut, n, offset, rng):
    """Renders Cherry Lights into stems, its bar 1 beat 1 at `offset` seconds. Returns (stems, info)."""
    plan = CL_PLANS[cut]
    g = Grid(CL_BPM, offset)
    bars = plan["bars"]
    last = bars
    six = g.beat / 4
    st = new_stems(n)
    kicks = []
    rb, rfrom, rto = plan["roll"]

    # ---------------- drums
    drums = Bus(n)
    claps = Bus(n)
    kick_bus = Bus(n)
    for bar in range(1, last):
        for beat in range(4):
            if plan["build"] == bar and beat == 3:
                continue  # the last beat of the build is the roll alone
            s = g.s(bar, beat)
            kick_bus.add(s, ins.kick_punch(1.0 if beat == 0 else 0.96))
            kicks.append(s)
        for beat in (1, 3):
            if bar == rb and beat >= rfrom:
                continue
            if plan["build"] == bar:
                continue
            sig, pre = ins.clap(rng.uniform(0.92, 1.0), rng)
            drums.add(g.s(bar, beat) - pre + int(0.002 * SR), sig, pan=0.0, gain=0.7)
            claps.add(g.s(bar, beat) - pre + int(0.002 * SR), sig, pan=0.0, gain=0.7)
        for k in range(16):
            beat = k / 4
            if bar == rb and beat >= rfrom:
                continue
            swing = 0.03 * 2 * six if k % 2 == 1 else 0.0
            s = g.s(bar, beat) + int((swing + rng.uniform(-0.0015, 0.0015)) * SR)
            if k % 4 == 2:
                drums.add(s, ins.hat(rng.uniform(0.85, 1.0), rng, decay=0.11, length=0.22, bright=0.6),
                          pan=0.22, gain=0.28)
            else:
                acc = [0.75, 0.42, 0, 0.55][k % 4] * rng.uniform(0.82, 1.12)
                drums.add(s, ins.hat(acc, rng, decay=0.028, length=0.08), pan=-0.28, gain=0.24)
    # the last bar: one hit
    s_end = g.s(last, 0)
    kick_bus.add(s_end, ins.kick_punch(1.0, length=0.6))
    kicks.append(s_end)
    for bar in plan["crash_bars"] + [last]:
        l, r = ins.crash(rng, length=2.8, decay=0.95 if bar != last else 1.1)
        drums.add(g.s(bar, 0), (l, r), gain=0.3 if bar != 9 else 0.22)
    # small fills into each caption change: two sixteenth snares on the "and-a" of 4
    for bar in plan["accents"]:
        if bar - 1 == rb:
            continue
        for beat, vel in ((3.5, 0.42), (3.75, 0.62)):
            drums.add(g.s(bar - 1, beat), ins.snare(vel, rng, 1.05), pan=0.08, gain=0.45)
    # the snare roll
    if plan["build"]:
        hits = []
        for beat in np.arange(0, 2, 0.5):
            hits.append(beat)
        for beat in np.arange(2, 3, 0.25):
            hits.append(beat)
        for beat in np.arange(3, 4, 0.125):
            hits.append(beat)
    else:
        hits = list(np.arange(rfrom, 3.0, 0.25)) + list(np.arange(3.0, rto, 0.125))
    for i, beat in enumerate(hits):
        x = (beat - hits[0]) / (rto - hits[0])
        vel = 0.3 + 0.7 * x ** 1.3
        drums.add(g.s(rb, beat), ins.snare(vel, rng, 0.95 + 0.25 * x), pan=0.06 * np.sin(i), gain=0.5)
    drums.mix(kick_bus, 0.92)
    room = make_ir(t60=0.8, predelay=0.01, seed=31, size=0.5, early=0.8)
    st["drums"].mix(drums, 1.0)
    st["drums"].mix(reverb(drums.scaled(1.0).apply(lambda x: svf(x, 300, 0, "hp")), room), 0.1)
    st["drums"].mix(reverb(claps, make_ir(t60=1.3, predelay=0.015, seed=17, size=0.9, damp=1.2)), 0.1)
    # under the drop's first kick, a short sub tail so the hinge lands with weight
    tt = np.arange(int(1.2 * SR)) / SR
    sub = np.sin(2 * np.pi * np.cumsum(34 + 26 * np.exp(-tt / 0.25)) / SR)
    sub *= np.minimum(1, tt / 0.03) * np.exp(-tt / 0.42)
    st["drums"].add(g.s(1, 0) + int(0.04 * SR), sub, gain=0.22)

    duck = sidechain_env(n, kicks, depth_db=9.0, release=0.17)
    duck_bass = sidechain_env(n, kicks, depth_db=7.0, release=0.12)

    # ---------------- bass: octaves in eighths
    bass = Bus(n)
    for bar in range(1, last):
        ch = CL_CHORDS[(bar - 1) % 4]
        root = CL_ROOT[ch]
        for e in range(8):
            beat = e / 2
            if plan["build"] == bar and beat >= 3.0:
                continue
            m = root if e % 2 == 0 else root + 12
            vel = 0.95 if e % 2 == 0 else 0.82
            bass.add(g.s(bar, beat), ins.octave_bass(m, vel, g.secs(0.42), rng))
    bass.add(s_end, ins.octave_bass(39, 1.0, g.secs(2.0), rng, tail=0.4))
    bass.gain_curve(duck_bass)
    st["bass"].mix(bass, 0.42)

    # ---------------- keys: the pumping pad, the stabs, the ringing chord at the end
    pad = Bus(n)
    for bar in range(1, last):
        ch = CL_CHORDS[(bar - 1) % 4]
        dur = g.bar
        tt = np.arange(int((dur + 1.0) * SR)) / SR + (g.t(bar) - offset)
        cut = 1900 + 800 * np.sin(2 * np.pi * tt / (4 * g.bar) - 1.2)
        if plan["build"] == bar:
            cut = cut * np.linspace(1, 2.8, len(cut))
        l, r = ins.supersaw(CL_PAD[ch], dur, rng, voices=7, detune=0.17, attack=0.006, release=0.12,
                            cutoff=cut, res=0.18, spread=0.95)
        pad.add(g.s(bar), (l, r))
    pad.apply(lambda x: svf(x, 210, 0.0, "hp"))
    pad.l, pad.r = widen(pad.l, pad.r, 1.3)
    pad.gain_curve(duck)
    stabs = Bus(n)
    accent_bars = [1] + plan["accents"]
    for bar in accent_bars:
        ch = CL_CHORDS[(bar - 1) % 4]
        l, r = ins.supersaw(CL_STAB[ch] + [CL_STAB[ch][0] - 12], g.secs(0.45), rng, voices=7, detune=0.2,
                            attack=0.002, release=0.14, cutoff=6500, res=0.1, spread=1.0, decay=0.18, sustain=0.35)
        stabs.add(g.s(bar), (l, r), gain=1.0)
    # the end: one stab on beat 1, then a ringing E flat chord with a long tail
    l, r = ins.supersaw(CL_STAB["Eb"] + [51], g.secs(0.5), rng, voices=7, detune=0.2, attack=0.002,
                        release=0.16, cutoff=7000, res=0.1, spread=1.0, decay=0.2, sustain=0.35)
    stabs.add(s_end, (l, r), gain=1.15)
    ring_len = n / SR - g.t(last) - 0.2
    tt = np.arange(int((ring_len + 2) * SR)) / SR
    ring_cut = 600 + 3200 * np.exp(-tt / 1.3)
    l, r = ins.supersaw([51, 55, 58, 63, 67, 70], ring_len * 0.35, rng, voices=7, detune=0.12,
                        attack=0.03, release=ring_len * 0.28, cutoff=ring_cut, res=0.12, spread=1.0,
                        decay=0.9, sustain=0.55)
    ring = Bus(n)
    ring.add(s_end, (l, r))
    plate = make_ir(t60=1.7, predelay=0.02, seed=9, size=1.0, damp=1.1)
    big = make_ir(t60=3.2, predelay=0.03, seed=13, size=1.5, damp=1.2)
    keys = Bus(n)
    keys.mix(pad, 0.36)
    keys.mix(stabs, 0.34)
    keys.mix(ring, 0.42)
    keys_verb = reverb(keys, plate)
    st["keys"].mix(keys)
    st["keys"].mix(keys_verb, 0.12)
    st["keys"].mix(reverb(stabs, big), 0.09)
    st["keys"].mix(reverb(ring, big), 0.22)

    # ---------------- lead: the pluck and its two-bar hook
    lead = Bus(n)
    for bar in plan["hook_bars"]:
        pos = (bar - 1) % 4
        phrase = {0: HOOK_A1, 1: HOOK_A2, 2: HOOK_A1, 3: HOOK_B2}[pos]
        until = plan["lead_until"].get(bar, 4.0)
        for six_i, m, ln, vel in phrase:
            beat = six_i / 4
            if beat >= until:
                continue
            s = g.s(bar, beat)
            lead.add(s, ins.pluck_lead(m, vel, ln * six * 0.9, rng))
            if bar in plan["octave_up"]:
                lead.add(s, ins.pluck_lead(m + 12, vel * 0.8, ln * six * 0.8, rng), gain=0.32)
    # a soft arpeggio of the chord in sixteenths, high and to the sides, once the hook is known
    arp = Bus(n)
    for bar in plan["arp_bars"]:
        ch = CL_CHORDS[(bar - 1) % 4]
        tones = sorted(CL_STAB[ch][1:]) + [CL_STAB[ch][1] + 12]
        order = [0, 1, 2, 3, 2, 1, 2, 3] * 2
        for k in range(16):
            m = tones[order[k]] + 12
            vel = (0.55 if k % 4 == 0 else 0.4) * rng.uniform(0.9, 1.05)
            arp.add(g.s(bar, k / 4), ins.pluck_lead(m, vel, six * 0.5, rng, tail=0.2), pan=0.45 if k % 2 else -0.45)
    arp.apply(lambda x: svf(x, 500, 0.0, "hp"))
    st["lead"].mix(arp, 0.07)
    st["lead"].mix(reverb(arp, plate), 0.03)
    dl, dr = pingpong(lead.l, lead.r, g.beat * 0.75 * SR, 0.32, lp=4500, hp=350)
    st["lead"].mix(lead, 0.3)
    st["lead"].l += dl * 0.07
    st["lead"].r += dr * 0.07
    st["lead"].mix(reverb(lead, plate, mono_in=True), 0.06)

    # ---------------- FX: risers into the build and the end
    fx = Bus(n)
    if plan["build"]:
        l, r = ins.riser(rng, g.bar, 400, 9000, 1.0)
        fx.add(g.s(rb, 0), (l, r), gain=0.1)
    else:
        l, r = ins.riser(rng, g.secs(2), 600, 9000, 1.0)
        fx.add(g.s(rb, 2), (l, r), gain=0.1)
    for bar in plan["accents"]:
        if bar - 1 == rb or bar == rb:
            continue
        l, r = ins.riser(rng, g.secs(1), 1500, 8000, 1.0)
        fx.add(g.s(bar - 1, 3), (l, r), gain=0.035)
    st["echo-fx"].mix(fx)

    info = {"grid": g, "bars": bars, "kicks": kicks, "kick_bus": kick_bus,
            "accent_bars": accent_bars, "end_s": s_end}
    return st, info
