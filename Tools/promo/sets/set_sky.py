#!/usr/bin/env python3
"""A famous set's sky (docs/marketing/playbook/skies.md): the DJ's crate as the social cut's galaxy, every song a star
round the disc by its key, every documented transition a line, and the famous set lit as the route through it. One
still frame, rendered by Tools/video/blender/sky.py, which reads this in place of flight.py's flight.

    /usr/bin/python3 Tools/promo/sets/set_sky.py <set folder> [out dir]
        -> <out>/flight.json (sky.py's --flight) and <out>/stars.json (every star where the camera sees it, for names)

    B="$HOME/Library/Application Support/Steam/steamapps/common/Blender/Blender.app/Contents/MacOS/Blender"
    "$B" -b --factory-startup -P Tools/video/blender/sky.py -- --flight <out>/flight.json --out <out>/sky \\
        --frames 0 --res 1080x1350                                     # the EEVEE look, about a minute
    ... --engine cycles --samples 96 --res 2160x2700                   # the still, about ten minutes on the Mac

Layout: the galaxy is flight.py's own (its arms, wash and dust), so these skies and the social cut are one family. A
song sits at its key's place on the wheel wash, on the arm that crosses there nearest the disc's middle, the minor key
just inside the arm's crest and the major just outside, as the Keys view rings them. Songs that share a key spread
along the arm. A song with no known key sits in the core's haze, white, so nothing says a key we don't know.

Data: <set folder>/Starhop Demo.segue.json from make_set.py: the crate's tracks (title, artist, key as tonic and
mode), its transitions, and its sets, the first being the famous one, in order.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, os.path.join(ROOT, "Tools", "video"))
import flight as FL  # noqa: E402  (the galaxy's shape, its wash and its dust sampler)

RES = (2160, 2700)          # the still's pixels: names are placed for these
VFOV = 44.0                 # degrees, vertical (sky.py fits the sensor vertically)
ELEV = math.radians(34)     # how steeply the camera looks down on the disc
# The look, for sky.py (its P() settings). From outside the disc its 45-odd stars can't light the gas the way the social
# cut's 150 did from inside it, so the gas glows more on its own. The crate's transitions are faint threads on the
# disc; the famous set's hops rise over it as the app's hop does, brighter and thicker. f/6 keeps the route sharp.
LOOK = dict(glowbase=0.4, glowhot=1.6, haloglow=0.14, routelift=0.28, maplift=0.0, mapline=0.9, maplw=0.003,
            routeline=9.0, routelw=0.007, fstop=6.0)


def camelot(key):
    """The key wheel's code for {"tonic": 0-11 (C = 0), "mode": "major"|"minor"}: C major 8B, A minor 8A."""
    if not key or "tonic" not in key:
        return None
    t = int(key["tonic"]) % 12
    major = key.get("mode", "major") == "major"
    rel = t if major else (t + 3) % 12        # a minor key shares its number with its relative major
    n = (rel * 7) % 12                        # steps round the circle of fifths from C
    return f"{(n + 7) % 12 + 1}{'B' if major else 'A'}"


def key_angle(n):
    """The disc angle at the middle of key n's slice of the wheel wash (flight.wheel_t's inverse)."""
    t = (n - 0.5) / 12
    th = 2 * math.pi * (t - FL.WHEEL_OFFSET)
    return math.atan2(math.sin(th), math.cos(th))


def crest_r(th, target=7.0, lo=3.6, hi=11.0):
    """The radius where an arm's crest crosses angle th: of the arms there, the one nearest `target`."""
    best = None
    for m in range(-6, 7):
        r = FL.R0 * math.exp((th - FL.PHASE - math.pi * m / (FL.ARMS / 2)) / FL.WIND)
        if lo <= r <= hi and (best is None or abs(r - target) < abs(best - target)):
            best = r
    return best if best is not None else target


def place(tracks, rng):
    """Each track's position: by key on its arm, spread along it; keyless ones in the core."""
    by_slot = {}
    for i, t in enumerate(tracks):
        by_slot.setdefault(t["code"], []).append(i)
    pos = [None] * len(tracks)
    for code, idx in by_slot.items():
        if code is None:
            for k, i in enumerate(idx):
                a = 2 * math.pi * (k + 0.5) / max(len(idx), 1) + rng.uniform(-0.3, 0.3)
                r = 0.9 + 0.35 * rng.random()
                pos[i] = np.array([r * math.cos(a), r * math.sin(a), rng.normal(0, 0.05)])
            continue
        n, ring = int(code[:-1]), code[-1]
        th0 = key_angle(n)
        for k, i in enumerate(idx):
            # 0, +1, -1, +2, -2 ... steps along the arm, 5 degrees each, within the key's 30-degree slice.
            step = (k + 1) // 2 * (1 if k % 2 else -1)
            th = th0 + math.radians(5.0 * step)
            r = crest_r(th) + (-0.42 if ring == "A" else 0.42) + rng.normal(0, 0.06)
            pos[i] = np.array([r * math.cos(th), r * math.sin(th), rng.normal(0, 0.06)])
    return pos


def look_at(eye, target, up=(0, 0, 1)):
    f = target - eye
    f = f / np.linalg.norm(f)
    right = np.cross(f, up)
    right /= np.linalg.norm(right)
    u = np.cross(right, f)
    return f, u, right


def project(p, eye, f, u, right):
    """A point in the still's pixels, and its depth; None behind the camera."""
    d = p - eye
    z = float(np.dot(d, f))
    if z <= 1e-3:
        return None
    k = (RES[1] / 2) / math.tan(math.radians(VFOV) / 2)
    return (RES[0] / 2 + float(np.dot(d, right)) / z * k, RES[1] / 2 - float(np.dot(d, u)) / z * k, z)


def arc_tops(route_p):
    """Where each hop's arc is highest (sky.py's bezier_pts: the middle, lifted by routelift of its length)."""
    out = []
    for a, b in zip(route_p, route_p[1:]):
        L = float(np.linalg.norm(b - a))
        out.append((a + b) / 2 + np.array([0, 0, LOOK["routelift"] * L * 0.5]))
    return np.array(out)


def frame_camera(route_p, all_p):
    """A camera looking down at the disc along the route: the route's long axis runs up the frame, its first song
    nearest, and the whole route (and most of the crate) fills the frame inside a margin."""
    c = np.mean(route_p, axis=0)
    xy = route_p[:, :2] - c[:2]
    _, _, vt = np.linalg.svd(xy, full_matrices=False)
    axis = vt[0]
    if np.dot(route_p[-1, :2] - route_p[0, :2], axis) < 0:
        axis = -axis
    # Stand behind the route's start, looking along it and down at its middle, then tilt the look until the route and
    # its arcs sit in the middle of the frame; take the nearest distance where they all fit inside the margin.
    back = -axis
    margin = 0.07
    pts3 = np.concatenate([route_p, arc_tops(route_p)])
    k = (RES[1] / 2) / math.tan(math.radians(VFOV) / 2)
    for dist in np.arange(8.0, 40.0, 0.25):
        eye = np.array([c[0] + back[0] * dist * math.cos(ELEV), c[1] + back[1] * dist * math.cos(ELEV), dist * math.sin(ELEV)])
        f, u, right = look_at(eye, c)
        for _ in range(4):
            ys = [q[1] for q in (project(p, eye, f, u, right) for p in pts3) if q is not None]
            off = (min(ys) + max(ys)) / 2 - RES[1] / 2       # positive: the content sits low, so look down more
            a = -math.atan(off / k)
            f = f * math.cos(a) + u * math.sin(a)
            f /= np.linalg.norm(f)
            u = np.cross(right, f)
        qs = [project(p, eye, f, u, right) for p in pts3]
        if all(q is not None and RES[0] * margin < q[0] < RES[0] * (1 - margin) and RES[1] * margin < q[1] < RES[1] * (1 - margin) for q in qs):
            return eye, eye + f * dist, f, u, right, dist
    raise SystemExit("no distance frames the route")


def dust(n=26000):
    """flight.py's dust without its flight's corridor (a still has no camera path to keep clear)."""
    rng = np.random.default_rng(20261202)
    pts = FL.disc_sample(n, arm_sigma=1.1, z_sigma=0.16, rmin=0.4, rmax=FL.R_DISC + 0.8, arm_frac=0.72, g=rng)
    m = n // 7
    rb = np.abs(rng.normal(0, 1.4, m)) + 0.05
    th = rng.random(m) * 2 * math.pi
    ph = np.arccos(rng.uniform(-1, 1, m))
    bulge = np.stack([rb * np.sin(ph) * np.cos(th), rb * np.sin(ph) * np.sin(th), rb * np.cos(ph) * 0.45], axis=1)
    out = []
    for p in np.concatenate([pts, bulge]):
        out.append([round(float(p[0]), 4), round(float(p[1]), 4), round(float(p[2]), 4), round(FL.wheel_t(p[0], p[1]), 4),
                    round(float(rng.random() ** 2.2), 3)])
    return out


def main(folder, out):
    lib = json.load(open(os.path.join(folder, "Starhop Demo.segue.json")))
    tracks = []
    for t in lib["tracks"]:
        a = t.get("analysis") or {}
        tracks.append(dict(id=t["id"], title=t["title"], artist=t.get("artist", ""), code=camelot(a.get("key")),
                           bpm=a.get("bpm")))
    index = {t["id"]: i for i, t in enumerate(tracks)}
    famous = lib["sets"][0]
    route = []
    for item in famous["items"]:
        i = index[item["trackId"]]
        if not route or route[-1] != i:
            route.append(i)
    rng = np.random.default_rng(20261202)
    pos = place(tracks, rng)
    on_route = set(route)
    stars = []
    for i, t in enumerate(tracks):
        col = FL.KEY.get(t["code"].replace("B", "A"), "#FFFFFF") if t["code"] else "#F2F4FA"
        stars.append(dict(p=[round(float(v), 5) for v in pos[i]], key=t["code"] or "", name=t["title"], artist=t["artist"],
                          role="route" if i in on_route else "", br=1.0 if i in on_route else 0.7, col=col,
                          bpm=t["bpm"] or 0))
    pairs = set()
    lines = []
    route_pairs = {tuple(sorted(p)) for p in zip(route, route[1:])}
    for l in lib.get("links", []):
        if l.get("kind") != "transition" or l["from"] not in index or l["to"] not in index:
            continue
        a, b = index[l["from"]], index[l["to"]]
        key = tuple(sorted((a, b)))
        if a == b or key in pairs or key in route_pairs:
            continue
        pairs.add(key)
        lines.append(dict(a=a, b=b, on=-10.0, dur=0.5, kind="map"))
    for a, b in zip(route, route[1:]):
        lines.append(dict(a=a, b=b, on=-10.0, dur=0.5, kind="route"))
    P = np.array([s["p"] for s in stars])
    eye, target, f, u, right, dist = frame_camera(P[route], P)
    focus = float(np.linalg.norm(target - eye))
    cam = dict(t=0.0, pos=[float(v) for v in eye], f=[float(v) for v in f], up=[float(v) for v in u], fov=VFOV,
               focus=round(focus, 4), soft=0.0)
    flight = dict(
        fps=30.0, frames=1, duration=1 / 30, still=True, look=LOOK,
        beats=dict(sheet=1e6, save=1e6, drop=1e6, booth=1e6, mix=1e6, req=1e6, route=1e6, button=1e6, card=1e6,
                   chase=[], hops=[], hopLen=0.5),
        galaxy=dict(radius=FL.R_DISC, arms=FL.ARMS, wind=FL.WIND, r0=FL.R0, phase=FL.PHASE, wheelOffset=FL.WHEEL_OFFSET,
                    keys=[FL.KEY[f"{k}A"] for k in range(1, 13)]),
        run=[], route=[stars[i]["name"] for i in route], cams=[cam], stars=stars, dust=dust(), lines=lines,
    )
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "flight.json"), "w") as fh:
        json.dump(flight, fh, separators=(",", ":"))
    seen = []
    for i, s in enumerate(stars):
        q = project(np.array(s["p"]), eye, f, u, right)
        seen.append(dict(i=i, name=s["name"], key=s["key"], route=route.index(i) if i in on_route else None,
                         x=None if q is None else round(q[0], 1), y=None if q is None else round(q[1], 1),
                         depth=None if q is None else round(q[2], 3)))
    with open(os.path.join(out, "stars.json"), "w") as fh:
        json.dump(dict(res=RES, route=route, stars=seen), fh, indent=1)
    keyless = sum(1 for t in tracks if not t["code"])
    print(f"{len(stars)} stars ({keyless} keyless), {len(lines)} lines, route of {len(route)}; camera {dist:.1f} out, "
          f"focus {focus:.1f}: {out}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    folder = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "build", "promo", "sets", os.path.basename(folder.rstrip("/")))
    main(folder, out)
