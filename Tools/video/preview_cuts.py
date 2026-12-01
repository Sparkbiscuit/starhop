#!/usr/bin/env python3
"""The App Preview's cut list, for Tools/video/preview/main.swift: the v3 board's bars timed to music v3, each shot on
its take.

    /usr/bin/python3 Tools/video/preview_cuts.py <phone|ipad> <raw dir> <out.json>

<raw dir> holds the takes as Tools/video/take.sh recorded them (<take>.mov and its <take>.yavg.txt), plus the stills
of the static bars (<name>.png, a plain launch on the same build). A take that isn't shot yet falls back to the
store's raw frame (PROMO_RAW, the main checkout's build/storeshots/raw), so the cut can be checked before the shoot.

The board (docs/marketing/store/storyboard/app-preview-v3.pdf): bars 7 to 20 of music v3, then the ring-out.
- 7 to 9   Jot, Velvet Static into Dovetail: the star lights a point every two beats, Save on 9 (the turn).
- 10 to 12 Glasshouse's page; Mixes Into scrolls up across 11; a touch on Low Orbit on 12's third beat.
- 13       The drop: the Star Map full bleed, its lines drawing on across the bar (the intro's second half).
- 14       One Song on Glasshouse.
- 15 to 16 Velvet Static's card, a touch on Path From Here on 15's last beat; the path lights a star a beat on 16.
- 17 to 18 Booth, Low Orbit into Kalimba Rain; Mixed In on 18's downbeat.
- 19 to 20 Friday at Kiln; a push in on its rows across 20.
- 21       The Star Map again, pulling back under the lockup; the frame and the music fade out together.
"""
import json
import os
import re
import sys

BEAT = 60 / 126
BAR = 4 * BEAT
# The music starts 0.05 beat before bar 7 (Tools/video/music.py, start beat 23.95), taking the piano's early attack.
OFF = 0.05 * BEAT
DURATION = 29.5


def bar(n, beat=0.0):
    return OFF + (n - 7) * BAR + beat * BEAT


def beat0(raw, take):
    """Beat 0 of a take: two beats after the first frame of its sync flash (take.sh's own reading)."""
    path = os.path.join(raw, take + ".yavg.txt")
    t = None
    for line in open(path):
        m = re.search(r"pts_time:([\d.]+)", line)
        if m:
            t = float(m.group(1))
            continue
        m = re.search(r"YAVG=([\d.]+)", line)
        if m and t is not None and float(m.group(1)) > 200:
            return t + 2 * BEAT
    sys.exit(f"no sync flash in {path}")


DEVICES = {
    # The 6.9" preview: 886 x 1920. The screen at 82% of the width, its top at 18.5% (the board's Place.onSky).
    "phone": dict(size=[886, 1920], raw=[1320, 2868], status=164,
                  screen=dict(width=0.82, top=0.185, corner=0.07),
                  caption=dict(size=0.072, lineHeight=1.06, maxWidth=0.86, sky=0.094, bleed=0.18),
                  lockup=dict(y=0.155, cap=0.07),
                  # The ring-out's map without its chrome: the status and nav bars and the view switcher feathered away.
                  ringout=[0.117, 0.21, 0.776, 0.826]),
}

# The store's raw frames stand in for takes not shot yet: (file, crop, taps in its pixels by shot).
PROMO_RAW = os.environ.get("PROMO_RAW", "build/storeshots/raw")
STANDIN = {
    "jot-flames": ("phone/07-jot-down.png", [0, 150, 1206, 2472], [(9, 0, 1051, 301)]),
    "song": ("phone/03-song.png", [0, 150, 1206, 2472], [(12, 2, 251, 2208)]),
    "route": ("phone/02-route.png", [0, 150, 1206, 2472], [(15, 3, 308, 832)]),
    "booth-mix": ("phone/04-booth.png", [0, 0, 1206, 2472], [(18, 0, 600, 2166)]),
}


def main(device, raw, out):
    d = DEVICES[device]
    W, H = d["size"]
    rw, rh = d["raw"]
    st = d["status"]
    screen = [0, st, rw, rh - st]          # a screen without its status bar
    booth = [0, 0, rw, rh - st]            # Booth has none; its home-indicator strip goes instead, for the same height
    whole = [0, 0, rw, rh]
    sw = W * d["screen"]["width"]
    top = H * d["screen"]["top"]

    def take(name, start, end, *, crop, at_bar, at_beat=0.0, caption, taps=(), move=None, hold_beats=None, place="sky"):
        """A shot from a take: the take's beat 0 falls on bar at_bar, beat at_beat of the music."""
        mov = os.path.join(raw, name + ".mov")
        if os.path.exists(mov):
            b0 = beat0(raw, name)
            t0 = b0 + (start - bar(at_bar, at_beat))
            shot = dict(movie=mov, t0=t0, crop=crop)
            if hold_beats is not None:
                shot["hold"] = b0 + hold_beats * BEAT
            shot["taps"] = [dict(t=bar(b, bt), x=x, y=y) for b, bt, x, y in taps]
        else:
            f, c, ts = STANDIN[name]
            shot = dict(still=os.path.join(PROMO_RAW, f), crop=c,
                        taps=[dict(t=bar(b, bt), x=x, y=y) for b, bt, x, y in ts])
            print(f"{name}: not shot, standing in with {f}")
        shot.update(start=start, end=end, place=place, caption=caption)
        if move:
            shot["move"] = move
        return shot

    def still(name, start, end, *, crop, caption, move=None, place="sky", movie=None, freeze=None):
        if movie:
            shot = dict(movie=os.path.join(raw, movie + ".mov"), freeze=freeze, crop=crop)
        else:
            shot = dict(still=os.path.join(raw, name + ".png"), crop=crop)
        shot.update(start=start, end=end, place=place, caption=caption)
        if move:
            shot["move"] = move
        return shot

    sky_b0 = beat0(raw, "sky-arrive")
    # The rows of Friday at Kiln (01 and 02) in the set's pixels, where the push in closes.
    rows_y = 1080
    rows_frame_y = top + (rows_y - st) / (rh - st) * (sw * (rh - st) / rw)
    shots = [
        take("jot-flames", 0.0, bar(10), crop=screen, at_bar=7, caption="Never lose a mix that worked"),
        # The page opens on 10's downbeat; the push is still settling, so the first half beat holds its last frame.
        take("song", bar(10), bar(13), crop=screen, at_bar=10, hold_beats=0.9, caption="Know what to play next"),
        dict(movie=os.path.join(raw, "sky-arrive.mov"), t0=sky_b0 + 4 * BEAT, crop=whole, start=bar(13), end=bar(14),
             place="bleed", caption="Your transitions, mapped"),
        still("onesong-glasshouse", bar(14), bar(15), crop=screen, caption="See where every song leads"),
        take("route", bar(15), bar(17), crop=screen, at_bar=15, caption="Find the way to any request (Pro)"),
        take("booth-mix", bar(17), bar(19), crop=booth, at_bar=16, caption="Your next mix, mid-set (Pro)"),
        still("set-kiln", bar(19), bar(21), crop=screen, caption="Plan the set, check every mix", movie="set-kiln", freeze=999,
              move=dict(a=bar(20), b=bar(21), **{"from": 1.0}, to=1.18, x=W / 2, y=rows_frame_y, ease="inout")),
        dict(movie=os.path.join(raw, "sky-arrive.mov"), freeze=999, crop=whole, start=bar(21), end=DURATION, place="bleed",
             move=dict(a=bar(21), b=DURATION, **{"from": 1.1}, to=1.0, x=W / 2, y=H * 0.55, ease="out"),
             dim=[bar(21), bar(21) + 0.6, 0.45], mask=[H * d["ringout"][0], H * d["ringout"][1], H * d["ringout"][2], H * d["ringout"][3]]),
    ]
    for s in shots:
        s.setdefault("taps", [])
    cuts = dict(size=d["size"], fps=30, duration=DURATION, sky="build/promo/previz/v3/ap-sky.png", screen=d["screen"],
                caption=d["caption"], shots=shots, lockup=dict(at=bar(21), **d["lockup"]), fadeOut=[DURATION - 0.9, DURATION])
    with open(out, "w") as f:
        json.dump(cuts, f, indent=1)
    print(f"{len(shots)} shots, {DURATION} s: {out}")


if __name__ == "__main__":
    main(*sys.argv[1:4])
