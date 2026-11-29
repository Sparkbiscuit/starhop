#!/usr/bin/python3
"""Writes the launch music's parts as Standard MIDI Files, for Logic Pro (music v2).

    /usr/bin/python3 Tools/music/logic/parts.py      # writes build/music/logic/midi/*.mid

Two songs, one MIDI file each, one track per part. Each file holds both cuts on one timeline, under
markers, so one Logic project and one bounce make both:

    Say It Slower (120 BPM, A flat major, 4B)
        bars 1 to 8     the trailer cut, ending in the echo-out bar
        bars 13 to 18   the preview cut, ending in the echo-out bar
    Cherry Lights (124 BPM, E flat major, 5B)
        bars 1 to 16    the trailer cut, then its ring-out
        bars 21 to 28   the preview cut, then its ring-out

Every melody, chord voicing and bassline here was written for Starhop; none quotes another song.
Drum notes follow Drum Machine Designer's General MIDI layout (kick C1 = 36, rim 37, snare 38,
clap 39, closed hat 42, open hat 46, crash 49).

macOS's Python 3.9 has no mido, so the file writer is here too (format 1, 960 ticks a beat).
"""
from __future__ import annotations

import json
import os
import random
import struct

PPQ = 960
OUT = "/Users/nichris/Desktop/Starhop/build/music/logic/midi"

KICK, RIM, SNARE, CLAP, CHH, OHH, CRASH = 36, 37, 38, 39, 42, 46, 49

# ============================================================== the MIDI file writer


def _vlq(n: int) -> bytes:
    out = [n & 0x7F]
    n >>= 7
    while n:
        out.append((n & 0x7F) | 0x80)
        n >>= 7
    return bytes(reversed(out))


def _chunk(kind: bytes, data: bytes) -> bytes:
    return kind + struct.pack(">I", len(data)) + data


def _meta(kind: int, data: bytes) -> bytes:
    return bytes([0xFF, kind]) + _vlq(len(data)) + data


def _track(events) -> bytes:
    """events: (tick, order, raw bytes). Sorted by tick, then order (note-offs before note-ons)."""
    out = b""
    last = 0
    for tick, _, raw in sorted(events, key=lambda e: (e[0], e[1])):
        out += _vlq(tick - last) + raw
        last = tick
    out += _vlq(0) + _meta(0x2F, b"")
    return _chunk(b"MTrk", out)


def write_smf(path, bpm, tracks, markers, end_beats):
    """tracks: list of (name, channel 0..15, notes); notes: (start_beats, length_beats, midi, velocity)."""
    tempo = int(round(60_000_000 / bpm))
    conductor = [
        (0, 0, _meta(0x03, b"Tempo")),
        (0, 1, _meta(0x58, bytes([4, 2, 24, 8]))),
        (0, 1, _meta(0x51, tempo.to_bytes(3, "big"))),
    ]
    for beats, text in markers:
        conductor.append((int(round(beats * PPQ)), 2, _meta(0x06, text.encode())))
    conductor.append((int(round(end_beats * PPQ)), 3, _meta(0x01, b"end")))
    chunks = [_track(conductor)]
    for name, ch, notes in tracks:
        ev = [(0, 0, _meta(0x03, name.encode()))]
        # a note never overlaps the next one of the same pitch: it ends a tick before that one starts
        nxt = {}
        for start, length, m, v in sorted(notes, key=lambda x: -x[0]):
            nxt[(start, m)] = nxt.get(("last", m))
            nxt[("last", m)] = start
        for start, length, m, v in notes:
            a = int(round(start * PPQ))
            b = max(a + 1, int(round((start + length) * PPQ)))
            following = nxt.get((start, m))
            if following is not None and following > start:
                b = min(b, int(round(following * PPQ)) - 1)
            v = max(1, min(127, int(round(v))))
            ev.append((a, 2, bytes([0x90 | ch, m, v])))
            ev.append((b, 1, bytes([0x80 | ch, m, 0])))
        chunks.append(_track(ev))
    header = _chunk(b"MThd", struct.pack(">HHH", 1, len(chunks), PPQ))
    with open(path, "wb") as f:
        f.write(header + b"".join(chunks))


# ============================================================== shared helpers


class Part:
    """Notes for one track, placed by (bar, sixteenth) inside a section that starts at `bar0`."""

    def __init__(self, swing=0.0, seed=1):
        self.notes = []
        self.swing = swing          # odd sixteenths are late by this fraction of a sixteenth
        self.rng = random.Random(seed)

    def at(self, bar0, bar, six, length_six, m, vel, cut=None, jitter=0.0, human=4, roll=0.0):
        """bar is the song's bar (1-based) inside the section; six is the sixteenth in the bar (0-15,
        may be fractional). cut: (bar, sixteenth) after which nothing sounds (the hard stop)."""
        start = ((bar0 - 1) + (bar - 1)) * 16 + six
        if abs(six - round(six)) < 1e-9 and int(round(six)) % 2 == 1:
            start += self.swing
        start += roll + self.rng.uniform(-jitter, jitter)
        end = start + length_six
        if cut is not None:
            cut_at = ((bar0 - 1) + (cut[0] - 1)) * 16 + cut[1]
            if start >= cut_at - 1e-6:
                return
            end = min(end, cut_at)
        v = vel + self.rng.randint(-human, human)
        self.notes.append((start / 4.0, (end - start) / 4.0, m, v))


# ============================================================== Say It Slower

SIS_BPM = 120
SIS_CUTS = {
    # bar0: where the cut's bar 1 sits on the project timeline.
    "trailer": {"bar0": 1, "bars": 8, "chords": ["Ab", "Fm", "Db", "Eb", "Ab", "Fm", "Db", "Eb"],
                "perc_from": 3, "kick_from": 4, "lead": {5: "hook", 6: "answer", 7: "turn", 8: "last"},
                "pickup_bar": 4, "fill_bar": 7, "pad_from": 4, "filter_bars": [1, 2]},
    "preview": {"bar0": 13, "bars": 6, "chords": ["Ab", "Fm", "Db", "Eb", "Ab", "Eb"],
                "perc_from": 2, "kick_from": 3, "lead": {4: "call", 5: "hook", 6: "last"},
                "pickup_bar": None, "fill_bar": None, "pad_from": 3, "filter_bars": [1]},
}

# Electric piano, right hand, rootless and voice-led: Abmaj9, Fm9, Dbmaj9, Eb9sus4 (min7 shapes on
# top of each root: Cm7, Abmaj7, Fm7, Bbm7).
SIS_EP = {"Ab": [58, 60, 63, 67], "Fm": [56, 60, 63, 67], "Db": [56, 60, 63, 65], "Eb": [56, 58, 61, 65]}
SIS_EP_LH = {"Ab": 44, "Fm": 41, "Db": 49, "Eb": 51}
SIS_PAD = {"Ab": [51, 55, 60], "Fm": [51, 56, 60], "Db": [53, 56, 60], "Eb": [53, 58, 61]}
# Two bars of chord stabs, alternating: (sixteenth, length in sixteenths, velocity).
SIS_COMP = [
    [(0, 5, 92), (6, 2, 70), (10, 5, 84)],
    [(0, 3, 88), (3, 3, 72), (6, 3, 80), (11, 2, 70), (14, 2, 66)],
]
# The rolling sub bass, per chord: (sixteenth, midi, length, velocity). A round root on 1, a ghost on
# the swung "e", the "and" of 2, an octave pop and a fifth on 3, then a step toward the next root.
SIS_BASS = {
    "Ab": [(0, 32, 3, 108), (3, 32, 1, 76), (6, 32, 2, 96), (10, 44, 1, 80), (11, 39, 2, 88), (14, 36, 2, 84)],
    "Fm": [(0, 29, 3, 108), (3, 29, 1, 76), (6, 29, 2, 96), (10, 41, 1, 80), (11, 36, 2, 88), (14, 32, 2, 84)],
    "Db": [(0, 37, 3, 108), (3, 37, 1, 76), (6, 37, 2, 96), (10, 49, 1, 78), (11, 32, 2, 88), (14, 34, 2, 84)],
    "Eb": [(0, 39, 3, 108), (3, 39, 1, 76), (6, 39, 2, 96), (10, 34, 1, 80), (11, 37, 2, 88), (14, 31, 2, 84)],
}
# The whistle: (beat in the bar, midi, length in beats, velocity). The hook says the title's rhythm,
# "say it slo-wer". The last line's last three notes, from beat 3, are the ones thrown into the echo;
# it ends on B flat, the fifth of E flat, so the echo rings true over Cherry Lights' E flat drop.
SIS_LEAD = {
    "pickup": [(2.0, 75, 0.5, 84), (2.5, 77, 0.5, 88), (3.0, 80, 0.5, 92), (3.5, 77, 0.5, 86)],
    "call": [(1.0, 77, 0.5, 86), (1.5, 80, 0.5, 90), (2.0, 82, 1.0, 100), (3.0, 80, 0.5, 86), (3.5, 77, 0.5, 84)],
    "hook": [(0.0, 75, 0.5, 96), (0.5, 79, 0.5, 92), (1.0, 84, 1.0, 108), (2.0, 82, 0.75, 98),
             (3.0, 79, 0.5, 86), (3.5, 80, 0.5, 88)],
    "answer": [(0.0, 72, 0.5, 92), (0.5, 75, 0.5, 90), (1.0, 80, 1.0, 104), (2.0, 79, 0.75, 96),
               (3.0, 77, 0.5, 86), (3.5, 75, 0.5, 84)],
    "turn": [(0.0, 77, 0.5, 94), (0.5, 80, 0.5, 92), (1.0, 84, 0.75, 106), (1.75, 85, 0.25, 90),
             (2.0, 84, 0.5, 96), (2.5, 80, 0.5, 88), (3.0, 82, 0.25, 84), (3.25, 84, 0.25, 88), (3.5, 82, 0.5, 92)],
    "last": [(0.0, 82, 0.5, 98), (0.5, 80, 0.5, 92), (1.0, 77, 0.75, 96),
             (2.0, 75, 0.5, 100), (2.5, 77, 0.5, 100), (3.0, 82, 0.5, 108)],
}


def say_it_slower():
    kick = Part(seed=11)
    drums = Part(swing=0.22, seed=12)
    bass = Part(swing=0.15, seed=13)
    keys = Part(swing=0.15, seed=14)
    pad = Part(seed=15)
    lead = Part(seed=16)
    info = {}
    for cut_name, c in SIS_CUTS.items():
        b0, bars = c["bar0"], c["bars"]
        cut = (bars, 14)                      # the echo-out bar, beat 4's "and": everything stops
        info[cut_name] = {"bar0": b0, "bars": bars, "stopSixteenth": 14, "throwBeat": 2.0}
        for bar in range(1, bars + 1):
            ch = c["chords"][bar - 1]
            # ---- keys: stabs from bar 1; a left-hand root until the bass arrives
            soft = 0 if bar >= c["kick_from"] else -10
            for six, ln, v in SIS_COMP[(bar - 1) % 2]:
                for k, m in enumerate(SIS_EP[ch]):
                    # rolled a hair, bottom note on the grid
                    keys.at(b0, bar, six, ln, m, v + soft - 4 + 2 * k, cut=cut, human=3, roll=0.06 * k)
            if bar < c["kick_from"]:
                keys.at(b0, bar, 0, 15, SIS_EP_LH[ch], 78, cut=cut)
            # ---- pad: a soft bed once the groove is in
            if bar >= c["pad_from"]:
                for m in SIS_PAD[ch]:
                    pad.at(b0, bar, 0, 16, m, 70, cut=cut, human=2)
            # ---- kick: four on the floor
            if bar >= c["kick_from"]:
                for beat in range(4):
                    kick.at(b0, bar, beat * 4, 2, KICK, 112 if beat == 0 else 104, cut=cut, human=2)
            elif bar == c["kick_from"] - 1:
                kick.at(b0, bar, 15, 1, KICK, 70, cut=cut)          # a soft pickup into the groove
            # ---- drums: soft clap on 2 and 4, rimshots, shuffled hats
            if bar >= c["perc_from"]:
                for six in (4, 12):
                    drums.at(b0, bar, six, 2, CLAP, 92, cut=cut)
                full = bar >= c["kick_from"]
                for six in range(16):
                    if six % 4 == 0:
                        v = 54 if full else 46
                    elif six % 4 == 2:
                        v = 82 if full else 70
                    else:
                        v = 44 if full else 0
                    if v:
                        drums.at(b0, bar, six, 1, CHH, v, cut=cut, human=6)
                if full:
                    for six in (2, 6, 10, 14):
                        drums.at(b0, bar, six, 2, OHH, 60 if six != 14 else 70, cut=cut, human=5)
                    for six in (3, 7, 10) if bar % 2 else (3, 9, 13):
                        drums.at(b0, bar, six, 1, RIM, 76, cut=cut, human=6)
            if c["fill_bar"] == bar:
                for six, v in ((12, 60), (13, 70), (14, 82), (15, 96)):
                    drums.at(b0, bar, six, 1, RIM, v, cut=cut)
                drums.at(b0, bar, 15, 1, CLAP, 70, cut=cut)
            # ---- bass: from the kick's bar
            if bar >= c["kick_from"]:
                for six, m, ln, v in SIS_BASS[ch]:
                    bass.at(b0, bar, six, ln * 0.9, m, v, cut=cut, human=3)
            # ---- lead
            phrase = c["lead"].get(bar)
            if phrase:
                for beat, m, ln, v in SIS_LEAD[phrase]:
                    lead.at(b0, bar, beat * 4, ln * 4 * 0.94, m, v, cut=cut, human=2)
            if c["pickup_bar"] == bar:
                for beat, m, ln, v in SIS_LEAD["pickup"]:
                    lead.at(b0, bar, beat * 4, ln * 4 * 0.9, m, v - 8, cut=cut, human=2)
    tracks = [("Kick", 9, kick.notes), ("Drums", 9, drums.notes), ("Bass", 1, bass.notes),
              ("Keys", 2, keys.notes), ("Pad", 3, pad.notes), ("Lead", 4, lead.notes)]
    markers = [(0, "Trailer cut"), ((SIS_CUTS["preview"]["bar0"] - 1) * 4, "Preview cut")]
    end_beats = (SIS_CUTS["preview"]["bar0"] - 1 + SIS_CUTS["preview"]["bars"] + 4) * 4
    return tracks, markers, end_beats, info


# ============================================================== Cherry Lights

CL_BPM = 124
CL_CUTS = {
    "trailer": {"bar0": 1, "bars": 16, "accents": [3, 5, 7, 9, 11, 13, 15], "roll": (15, 0.0),
                "build": 15, "octave_up": [9, 10, 11, 12], "crash": [1, 9], "lead_until": {}},
    "preview": {"bar0": 21, "bars": 8, "accents": [2, 4, 6, 7], "roll": (7, 2.0),
                "build": None, "octave_up": [], "crash": [1], "lead_until": {7: 2.0}},
}
CL_CHORDS = ["Eb", "Bb", "Cm", "Ab"]
# House piano, bright: triad plus the octave on top.
CL_PIANO = {"Eb": [63, 67, 70, 75], "Bb": [62, 65, 70, 74], "Cm": [63, 67, 72, 75], "Ab": [63, 68, 72, 75]}
CL_PIANO_RHYTHM = [(0, 2, 104), (3, 2, 88), (6, 2, 96), (10, 2, 90), (13, 2, 86)]
CL_PIANO_TURN = [(0, 2, 104), (3, 2, 88), (6, 2, 96), (8, 1, 80), (10, 2, 92), (12, 1, 84), (14, 2, 96)]
CL_PAD = {"Eb": [55, 58, 63, 67], "Bb": [53, 58, 62, 65], "Cm": [55, 60, 63, 67], "Ab": [56, 60, 63, 67]}
CL_STAB = {"Eb": [51, 63, 67, 70, 75], "Bb": [46, 62, 65, 70, 74], "Cm": [48, 63, 67, 72, 75], "Ab": [44, 63, 68, 72, 75]}
CL_ROOT = {"Eb": 39, "Bb": 34, "Cm": 36, "Ab": 32}
# The hook, four bars that say it twice: a rising call, then an answer that comes home.
CL_HOOK = [
    [(0, 79, 2, 104), (3, 82, 2, 96), (6, 84, 3, 108), (10, 82, 2, 96), (12, 79, 3, 98)],
    [(0, 77, 2, 100), (3, 82, 2, 94), (6, 86, 3, 110), (10, 84, 1.5, 96), (12, 82, 4, 100)],
    [(0, 79, 2, 104), (3, 82, 2, 96), (6, 84, 3, 108), (10, 87, 2, 112), (12, 86, 3, 104)],
    [(0, 84, 2, 104), (3, 82, 2, 96), (6, 80, 3, 104), (10, 79, 2, 96), (12, 75, 2, 92), (14, 77, 2, 96)],
]


def cherry_lights():
    kick = Part(seed=21)
    drums = Part(swing=0.08, seed=22)
    bass = Part(seed=23)
    piano = Part(seed=24)
    pad = Part(seed=25)
    lead = Part(seed=26)
    stabs = Part(seed=27)
    info = {}
    for cut_name, c in CL_CUTS.items():
        b0, last = c["bar0"], c["bars"]
        rb, rfrom = c["roll"]
        info[cut_name] = {"bar0": b0, "bars": last, "accents": c["accents"]}
        for bar in range(1, last):
            ch = CL_CHORDS[(bar - 1) % 4]
            build = c["build"] == bar
            # ---- kick: four on the floor; the build's last beat is the roll alone
            for beat in range(4):
                if build and beat == 3:
                    continue
                kick.at(b0, bar, beat * 4, 2, KICK, 118 if beat == 0 else 110, human=2)
            # ---- claps, hats
            for six in (4, 12):
                if bar == rb and six / 4 >= rfrom:
                    continue
                if build:
                    continue
                drums.at(b0, bar, six, 2, CLAP, 108, human=4)
            for six in range(16):
                if bar == rb and six / 4 >= rfrom:
                    continue
                if six % 4 == 2:
                    drums.at(b0, bar, six, 2, OHH, 96, human=5)
                else:
                    drums.at(b0, bar, six, 1, CHH, [84, 52, 0, 66][six % 4], human=6)
            # ---- bass: offbeat roots with an octave bounce
            for six, up, ln, v in ((2, 0, 1.6, 112), (6, 0, 1.6, 108), (7, 12, 0.8, 84), (10, 0, 1.6, 110),
                                   (14, 0, 1.0, 104), (15, 12, 0.8, 86)):
                if build and six >= 12:
                    continue
                bass.at(b0, bar, six, ln, CL_ROOT[ch] + up, v, human=3)
            # ---- piano: the house riff; the fourth bar of each four turns it round
            rhythm = CL_PIANO_TURN if (bar - 1) % 4 == 3 else CL_PIANO_RHYTHM
            for six, ln, v in rhythm:
                if build and six >= 12:
                    continue
                for k, m in enumerate(CL_PIANO[ch]):
                    piano.at(b0, bar, six, ln, m, v - 6 + 3 * k, human=3)
            # ---- pad: held chords, pumped by the kick in the mix
            for m in CL_PAD[ch]:
                pad.at(b0, bar, 0, 16, m, 84, human=2)
            # ---- lead: the hook
            until = c["lead_until"].get(bar, 4.0)
            if not build:
                for six, m, ln, v in CL_HOOK[(bar - 1) % 4]:
                    if six / 4 >= until:
                        continue
                    lead.at(b0, bar, six, ln * 0.92, m, v, human=3)
                    if bar in c["octave_up"]:
                        lead.at(b0, bar, six, ln * 0.85, m + 12, v - 26, human=3)
        # ---- crashes, accents, fills
        for bar in c["crash"]:
            drums.at(b0, bar, 0, 8, CRASH, 112)
        for bar in [1] + c["accents"]:
            ch = CL_CHORDS[(bar - 1) % 4]
            for m in CL_STAB[ch]:
                stabs.at(b0, bar, 0, 2.5, m, 110 if bar == 1 else 100, human=2)
            if bar - 1 != rb and bar != 1:
                for six, v in ((14, 64), (15, 88)):          # two sixteenth snares into the change
                    drums.at(b0, bar - 1, six, 1, SNARE, v)
        # ---- the snare roll
        if c["build"]:
            hits = [b * 0.5 for b in range(4)] + [2 + b * 0.25 for b in range(4)] + [3 + b * 0.125 for b in range(8)]
        else:
            hits = [rfrom + b * 0.25 for b in range(int((3 - rfrom) * 4))] + [3 + b * 0.125 for b in range(8)]
        for beat in hits:
            x = (beat - hits[0]) / (4.0 - hits[0])
            drums.at(b0, rb, beat * 4, 0.5, SNARE, 40 + 80 * x ** 1.3, human=2)
        # ---- the last bar: one stab on beat 1, then the ringing E flat chord
        kick.at(b0, last, 0, 2, KICK, 120)
        drums.at(b0, last, 0, 12, CRASH, 118)
        bass.at(b0, last, 0, 6, 39, 112)
        for m in CL_STAB["Eb"]:
            stabs.at(b0, last, 0, 3, m, 116)
        for m in CL_PIANO["Eb"] + [51]:
            piano.at(b0, last, 0, 16, m, 100)
        for m in [51, 55, 58, 63, 67, 70]:
            pad.at(b0, last, 0, 24, m, 92)
    tracks = [("Kick", 9, kick.notes), ("Drums", 9, drums.notes), ("Bass", 1, bass.notes),
              ("Piano", 2, piano.notes), ("Pad", 3, pad.notes), ("Lead", 4, lead.notes), ("Stabs", 5, stabs.notes)]
    markers = [(0, "Trailer cut"), ((CL_CUTS["preview"]["bar0"] - 1) * 4, "Preview cut")]
    end_beats = (CL_CUTS["preview"]["bar0"] - 1 + CL_CUTS["preview"]["bars"] + 4) * 4
    return tracks, markers, end_beats, info


def main():
    os.makedirs(OUT, exist_ok=True)
    layout = {}
    for name, bpm, fn in (("say-it-slower", SIS_BPM, say_it_slower), ("cherry-lights", CL_BPM, cherry_lights)):
        tracks, markers, end_beats, info = fn()
        kick = next(n for t, _, n in tracks if t == "Kick")
        for cut in info.values():
            a, b = (cut["bar0"] - 1) * 4, (cut["bar0"] - 1 + cut["bars"]) * 4
            # where each kick sits, in beats from the cut's bar 1 (assemble.py checks the bounce against it)
            cut["kickBeats"] = sorted(round(s - a, 6) for s, _, _, _ in kick if a <= s < b)
        write_smf(os.path.join(OUT, f"{name}.mid"), bpm, tracks, markers, end_beats)
        # one file per part as well, for importing a single track again
        for tname, ch, notes in tracks:
            write_smf(os.path.join(OUT, f"{name}-{tname.lower()}.mid"), bpm, [(tname, ch, notes)], markers, end_beats)
        layout[name] = {"bpm": bpm, "cuts": info, "projectBars": end_beats / 4,
                        "tracks": {t: len(n) for t, _, n in tracks}}
        print(name, bpm, "BPM,", {t: len(n) for t, _, n in tracks})
    json.dump(layout, open(os.path.join(OUT, "layout.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
