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
    "phone": dict(size=[886, 1920], raw=[1320, 2868], status=164, sky="build/promo/previz/v3/ap-sky.png", touchRadius=0.036,
                  screen=dict(width=0.82, top=0.185, corner=0.07),
                  caption=dict(size=0.072, lineHeight=1.06, maxWidth=0.86, sky=0.094, bleed=0.18),
                  lockup=dict(y=0.155, cap=0.07),
                  # The ring-out's map without its chrome: the status and nav bars and the view switcher feathered away.
                  ringout=[0.117, 0.21, 0.776, 0.826],
                  # Touches, in the take's pixels: the rating star's points (a tap on a point sets the rating to it,
                  # clockwise from the top), Save, Low Orbit's row, Path From Here, Mixed In.
                  touch=dict(star1=(124, 968), star2=(173, 1004), star3=(155, 1062), star4=(93, 1062), save=(1156, 312),
                             lowOrbit=(360, 610), pathFromHere=(360, 656),
                             # Mixed In: the cap dragged across its track, landing as the take confirms on beat 8.
                             mixedIn=(216, 2476, 1122, 2476, 0.1)),
                  # Booth has no status bar; its End row and its Back and Request row both stay.
                  booth=[0, 30, 1320, 2770],
                  songHold=3.1, setRows=1080,
                  routeLate=0.66),
    # The 13" iPad preview: 1200 x 1600, the take 2064 x 2752 upright with the sidebar hidden. The screen at 78%, its
    # top at 19%, so its foot clears the frame's edge by the phone's 4%; the caption a little smaller, the same 3.5%
    # of the height. A fingertip is 19 pt, as on the phone, at the iPad's scale.
    "ipad": dict(size=[1200, 1600], raw=[2064, 2752], status=48, sky="build/promo/previz/v3/ap-sky-ipad.png",
                 touchRadius=0.0144,
                 screen=dict(width=0.78, top=0.19, corner=0.025),
                 caption=dict(size=0.054, lineHeight=1.06, maxWidth=0.86, sky=0.095, bleed=0.17),
                 lockup=dict(y=0.15, cap=0.05),
                 ringout=[0.12, 0.22, 1.0, 1.0],
                 # The Jot sheet's star (a point each, clockwise from the top), Save, Low Orbit in the inspector's Mixes
                 # Into, Path From Here on Velvet Static's card, and the cap dragged across for Mixed In.
                 touch=dict(star1=(535, 1212), star2=(578, 1240), star3=(561, 1290), star4=(509, 1290), save=(1548, 777),
                            lowOrbit=(1530, 770), pathFromHere=(600, 380), mixedIn=(144, 2436, 1960, 2436, 0.1)),
                 booth=[0, 20, 2064, 2704],
                 # The iPad draws the path as the card's button is pressed, with no reframe first.
                 routeLate=0.0,
                 songHold=4.3, setRows=680,
                 # Jot is a form sheet in the middle of the map: the screen comes in on it, slowly, across the shot.
                 jotPush=(1.3, 1.45),
                 # The song page is the inspector beside the Library: the screen pushes in on it while the page
                 # settles, so Mixes Into reads. [left, right] in the take's pixels, and the push.
                 songInspector=[1338, 2064], songPush=2.2),
}

# The full-screen cut (the default since 2026-12-02): each shot's caption and where its centre sits, as a share of the
# frame's height, in the part of that screen with room for it; None runs the shot without one. The lockup's centre
# sits in the map's clear sky under its bar.
FULL = {
    "phone": dict(captionSize=0.062, lockup=0.185, captions={
        # Gone a beat after Save (on 9), before the sheet closes onto the map's names.
        "jot-flames": ("Never lose a mix that worked", 0.66, dict(until=(9, 1))),
        "sky-arrive": ("Your transitions, mapped", 0.185),
        "route": ("Find the way to any request (Pro)", 0.81),
        # Booth's band is the top of the screen: the caption waits half a beat past Mixed In (on 18), when the band
        # has moved on and its top is clear, so it never sits on Up Next's name.
        "booth-mix": ("Your next mix, mid-set (Pro)", 0.075, dict(at=(18, 0.5))),
    }),
    # The iPad's Star Map at Fit has names nearly everywhere, so the drop runs without a caption; Jot's sits on the
    # sheet's empty foot, centred on the sheet; the route's waits until the map has framed the route (from 16's
    # downbeat), when the foot of the map is clear.
    "ipad": dict(captionSize=0.046, lockup=0.15, captions={
        "jot-flames": ("Never lose a mix that worked", 0.64, dict(x=0.412, width=0.4, until=(9, 1))),
        "onesong-glasshouse": ("See where every song leads", 0.22),
        "route": ("Find the way to any request (Pro)", 0.85, dict(at=(16, 0.5))),
        "booth-mix": ("Your next mix, mid-set (Pro)", 0.76),
    }),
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
    booth = d["booth"]
    whole = [0, 0, rw, rh]
    sw = W * d["screen"]["width"]
    top = H * d["screen"]["top"]

    def tap(b, bt, x, y, x2=None, y2=None, d=None):
        """A touch on bar b, beat bt; with (x2, y2, d) a drag there over d seconds."""
        t = dict(t=bar(b, bt), x=x, y=y)
        if x2 is not None:
            t.update(x2=x2, y2=y2, d=d)
        return t

    def take(name, start, end, *, crop, at_bar, at_beat=0.0, caption, taps=(), move=None, hold_beats=None, place="sky",
             late=0.0):
        """A shot from a take: the take's beat 0 falls on bar at_bar, beat at_beat of the music. late: how long the app
        takes to show a cue (the route reframes first), so the take is moved that much earlier against the music."""
        mov = os.path.join(raw, name + ".mov")
        if os.path.exists(mov):
            b0 = d.get("beat0", {}).get(name) or beat0(raw, name)
            t0 = b0 + late + (start - bar(at_bar, at_beat))
            shot = dict(movie=mov, t0=t0, crop=crop)
            if hold_beats is not None:
                shot["hold"] = b0 + hold_beats * BEAT
            shot["taps"] = [tap(*a) for a in taps]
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
    rows_y = d["setRows"]
    rows_frame_y = top + (rows_y - st) / (rh - st) * (sw * (rh - st) / rw)
    t = d["touch"]
    song_push = None
    if "songPush" in d:
        # Scale round a point that brings the inspector's centre to the frame's, the screen's top held in place.
        k = d["songPush"]
        x0, x1 = d["songInspector"]
        cx = (W - sw) / 2 + ((x0 + x1) / 2) / rw * sw
        song_push = dict(a=bar(10, 0.5), b=bar(10, 3.5), **{"from": 1.0}, to=k, x=(W / 2 - k * cx) / (1 - k), y=top,
                         ease="inout")
    jot_push = None
    if "jotPush" in d:
        k0, k1 = d["jotPush"]
        jot_push = dict(a=0.0, b=bar(10), **{"from": k0}, to=k1, x=W / 2, y=top, ease="inout")
    shots = [
        # The star lights a point every two beats, each from a touch on that point; Save on 9.
        take("jot-flames", 0.0, bar(10), crop=screen, at_bar=7, caption="Never lose a mix that worked", move=jot_push,
             taps=[(7, 0, *t["star1"]), (7, 2, *t["star2"]), (8, 0, *t["star3"]), (8, 2, *t["star4"]), (9, 0, *t["save"])]),
        # The page is built and pushed 0.64 s after its cue and settles by beat 3, so 10 holds it settled until then
        # (the same picture); Mixes Into scrolls up from beat 4, exactly on 11.
        take("song", bar(10), bar(13), crop=screen, at_bar=10, hold_beats=d["songHold"], caption="Know what to play next",
             taps=[(12, 2, *t["lowOrbit"])], move=song_push),
        dict(movie=os.path.join(raw, "sky-arrive.mov"), t0=sky_b0 + 4 * BEAT, crop=whole, start=bar(13), end=bar(14),
             place="bleed", caption="Your transitions, mapped"),
        still("onesong-glasshouse", bar(14), bar(15), crop=screen, caption="See where every song leads"),
        # The map reframes on the route before it draws, 0.66 s after the cue: moved that much, the touch on Path From
        # Here falls on 15's last beat and the stars land on 16's four.
        take("route", bar(15), bar(17), crop=screen, at_bar=15, late=d["routeLate"], caption="Find the way to any request (Pro)",
             taps=[(15, 3, *t["pathFromHere"])]),
        take("booth-mix", bar(17), bar(19), crop=booth, at_bar=16, caption="Your next mix, mid-set (Pro)",
             taps=[(18, -0.35, *t["mixedIn"])]),
        still("set-kiln", bar(19), bar(21), crop=screen, caption="Plan the set, check every mix", movie="set-kiln", freeze=999,
              move=dict(a=bar(20), b=bar(21), **{"from": 1.0}, to=1.18, x=W / 2, y=rows_frame_y, ease="inout")),
        dict(movie=os.path.join(raw, "sky-arrive.mov"), freeze=999, crop=whole, start=bar(21), end=DURATION, place="bleed",
             move=dict(a=bar(21), b=DURATION, **{"from": 1.1}, to=1.0, x=W / 2, y=H * 0.55, ease="out"),
             dim=[bar(21), bar(21) + 0.6, 0.45], mask=[H * d["ringout"][0], H * d["ringout"][1], H * d["ringout"][2], H * d["ringout"][3]]),
    ]
    # The sky takes the colour of the song on screen (Tools/video/preview/main.swift, Motion): Velvet Static's 12A on Jot,
    # Glasshouse's 9A on its page and in One Song, the route from 12A to Tidewater's 8A as it lights across 16, Kalimba
    # Rain's 10A on Booth, swelling on Mixed In, and Lemonade Lido's 7B on the set's first rows.
    washes = {"jot-flames": dict(wash=["12A"]), "song": dict(wash=["9A"]), "onesong-glasshouse": dict(wash=["9A"]),
              "route": dict(wash=["12A", "8A"], washAt=[bar(16), bar(17)]),
              "booth-mix": dict(wash=["10A"], swell=[bar(18)]), "set-kiln": dict(wash=["7B"])}
    for s in shots:
        s.setdefault("taps", [])
        name = os.path.splitext(os.path.basename(s.get("movie") or s.get("still") or ""))[0]
        if s["place"] == "sky" and name in washes:
            s.update(washes[name])
    lockup = dict(at=bar(21), **d["lockup"])
    caption = d["caption"]
    full = os.environ.get("FRAMED") != "1"
    if full:
        # Full screen (App Review 2.3.4, the 1.0.1 rejection of 2026-12-02: "framing around the video screen capture").
        # Every shot is the whole take filling the frame: no floated screen, no sky round it, no feathered bars. A
        # caption sits only where its screen has room, so it never covers what the app is doing; a screen with no
        # room runs without one. "(Pro)" stays on every Pro feature's shot (Guideline 2.3.2).
        f = FULL[device]
        k = max(W / rw, H / rh)
        oy = (H - rh * k) / 2
        for s in shots:
            name = os.path.splitext(os.path.basename(s.get("movie") or s.get("still") or ""))[0]
            if s is shots[-1]:
                name = "ringout"
            s["crop"] = whole
            s["place"] = "bleed"
            for key in ("wash", "washAt", "swell", "mask"):
                s.pop(key, None)
            words, y, *more = f["captions"].get(name, (None, None))
            opts = more[0] if more else {}
            s["caption"] = words
            if y is not None:
                s["captionY"] = y
            if "at" in opts:
                s["captionAt"] = bar(*opts["at"])
            if "until" in opts:
                s["captionEnd"] = bar(*opts["until"])
            for key in ("x", "width"):
                if key in opts:
                    s["caption" + key.capitalize()] = opts[key]
            if name in ("jot-flames", "song"):
                s.pop("move", None)    # the iPad's pushes were onto a floated screen; full screen holds the device's view
            if name == "set-kiln":
                s["move"] = dict(a=bar(20), b=bar(21), **{"from": 1.0}, to=1.1, x=W / 2, y=oy + rows_y * k, ease="inout")
        lockup["y"] = f["lockup"]
        caption = dict(caption, size=f["captionSize"])
    cuts = dict(size=d["size"], fps=30, duration=DURATION, sky=d["sky"], touch=d["touchRadius"], screen=d["screen"],
                caption=caption, shots=shots, lockup=lockup, fadeOut=[DURATION - 0.9, DURATION], full=full)
    with open(out, "w") as f:
        json.dump(cuts, f, indent=1)
    print(f"{len(shots)} shots, {DURATION} s: {out}")


if __name__ == "__main__":
    main(*sys.argv[1:4])
