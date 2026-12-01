#!/usr/bin/env python3
"""The social cut's galaxy and the one path the camera flies through it, as data for Blender and the film's UI.

    /usr/bin/python3 Tools/video/flight.py [out.json]          # default build/video/flight.json
    /usr/bin/python3 Tools/video/flight.py --probe             # the path's speeds and turns, and the checks

Nick's notes on the second cut (2026-11-30): the galaxy has to look rendered, not drawn, and the camera has to fly
forward like an FPV drone along the disc, cinematic and smooth: never back to where it's been, turning by banking,
looking down by pitching. So the film is one flight inward along a spiral arm. It skims the arm's inner edge,
with the arm's gas on one side and the core across the gap on the other, and the story's stars sit on the way:

    Velvet Static to Signal Fire   the drop: the saved hop lights and the light runs on through the library's
                                   saved mixes, Dovetail, Iron Bloom, Overpass (Tools/storeshots/demo/make_demo.py),
                                   a hop every two beats, one key round the wheel each, the camera chasing it
    Tidewater into Glasshouse      Booth's Now and Up Next; Mixed In draws the hop and the camera takes it
    Glasshouse to Satellite Hearts the request: Night Ferry, Ferris Wheel, three hops, lit hop by hop below the
                                   camera as it rises into the sign-off

The rest of the sky is the demo library's names on the arms' stars, a key-wheel colour wash round the disc (the
Keys view's order), and the map's lines between neighbours. Everything is in one frame: the disc in the xy plane,
z up, about 12 units across the radius.

Out: fps, the beat times, every frame's camera (position, forward, up, vertical fov, focus distance, f-stop), the
song stars (position, key, name, role), the dust, the lines with the time each lights, and the gold hops' times.
"""
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

FPS = 30.0
DUR = 24.9
N = int(round(DUR * FPS))
BEAT = 60.0 / 126.0
BAR = 4 * BEAT


def T(b, beats=0.0):
    """A bar (and beats into it) of the full song, as seconds in this cut, which opens on bar 10's fourth beat."""
    return (b - 12) * BAR + (beats + 5) * BEAT


tSheet, tSave, tDrop = T(11, 2), T(12, 3), T(13)
tBooth, tMix, tReq, tRoute, tButton, tCard = T(16), T(17), T(18), T(19), T(21), T(22)
# The hops are the cut's best moment, so they're the drop (Nick, 2026-12-01): every hop leaves on a beat and lands on
# the next. The drop's run, a hop every two beats through bars 13 and 14; the request's route, through 19 and 20.
RUN = ["Velvet Static", "Dovetail", "Iron Bloom", "Overpass", "Signal Fire"]
CHASE = [T(13), T(13, 2), T(14), T(14, 2)]
HOPS = [T(19), T(19, 2), T(20)]
HOP_LEN = BEAT

# The key colours on dark (KeyPaletteTable.swift), the A ring and the B ring.
KEY = {"1A": "#0BC7A6", "2A": "#68C36D", "3A": "#A8B532", "4A": "#D6A20A", "5A": "#F28E42", "6A": "#FB817A",
       "7A": "#F37FB0", "8A": "#DA87DE", "9A": "#B296FF", "10A": "#81A8FF", "11A": "#22B8FB", "12A": "#0DC1D0"}

# The demo library: title, artist, key, BPM (Tools/storeshots/demo/make_demo.py, read, not copied).
sys.path.insert(0, os.path.join(ROOT, "Tools", "storeshots", "demo"))
import make_demo  # noqa: E402

DEMO = [(t, a, k, bpm) for _, t, a, k, bpm, *_ in make_demo.SONGS]

# ---------------------------------------------------------------- the galaxy's shape

R_DISC = 12.0
ARMS = 2
PITCH = math.radians(24.0)
WIND = 1.0 / math.tan(PITCH)          # how far an arm turns per unit of ln r
R0 = 2.5                              # where the arms leave the core
PHASE = 0.0


def arm_phase(x, y):
    """How far round from the nearest arm a point is, in the arms' own phase (0 on an arm, pi/ARMS between)."""
    r = max(math.hypot(x, y), 1e-6)
    th = math.atan2(y, x)
    ph = (th - PHASE - WIND * math.log(r / R0)) * ARMS
    return math.atan2(math.sin(ph), math.cos(ph)) / ARMS


WHEEL_OFFSET = 0.24       # turns the wash so the flight runs blue, violet, pink, and warm into the core


def wheel_t(x, y):
    """Where a point sits on the key wheel's wash, 0 to 1 round the disc (the Keys view's order)."""
    return (math.atan2(y, x) / (2 * math.pi) + 1.0 + WHEEL_OFFSET) % 1.0


def wash_key(x, y, ring="A"):
    k = int(wheel_t(x, y) * 12) % 12 + 1
    return f"{k}{ring}"


# ---------------------------------------------------------------- the path: inward along arm 0, on its inner edge

def arm_point(theta, inset):
    """Arm 0 at angle theta (unwrapped), moved `inset` toward the core."""
    r = R0 * math.exp((theta - PHASE) / WIND) - inset
    return np.array([r * math.cos(theta), r * math.sin(theta)])


TH0 = PHASE + WIND * math.log(11.8 / R0)       # where the flight starts, near the rim
TH1 = PHASE + WIND * math.log(1.7 / R0)        # past where it ends, over the core


def inset_at(u):
    """How far inside the arm's crest the path runs, by the fraction of the way in: skimming the inner edge."""
    return 0.55 + 0.25 * math.sin(u * math.pi)


_th = np.linspace(TH0, TH1, 4000)
_xy = np.array([arm_point(t, inset_at(i / (len(_th) - 1))) for i, t in enumerate(_th)])
_seg = np.linalg.norm(np.diff(_xy, axis=0), axis=1)
_s = np.concatenate([[0], np.cumsum(_seg)])
PATH_LEN = float(_s[-1])


def path_xy(s):
    s = min(max(s, 0.0), PATH_LEN)
    return np.array([np.interp(s, _s, _xy[:, 0]), np.interp(s, _s, _xy[:, 1])])


def path_dir(s):
    a, b = path_xy(s - 0.05), path_xy(s + 0.05)
    d = b - a
    return d / np.linalg.norm(d)


def left_of(d):
    return np.array([-d[1], d[0]])


# ---------------------------------------------------------------- time: the speed, the height, where the eye goes

def smooth_curve(knots, sigma, dt=1 / 240):
    """A piecewise-linear curve through (t, v) knots, Gaussian-smoothed: no corners anywhere."""
    t = np.arange(-2.0, DUR + 2.0, dt)
    v = np.interp(t, [k[0] for k in knots], [k[1] for k in knots])
    n = int(sigma * 4 / dt)
    g = np.exp(-0.5 * (np.arange(-n, n + 1) * dt / sigma) ** 2)
    g /= g.sum()
    v = np.convolve(np.pad(v, n, mode="edge"), g, mode="valid")
    return t, v


# Ground speed along the path, units a second. Slow where there's something to read, a surge on the drop, a run
# down the route, and never zero: the camera always has somewhere to go.
# Second pass (Nick: "not energetic enough... less wobbly"): faster where it was slowest, lower, and steadier.
# The path is the arm, rim to core, so speed is a budget: the open gets most of it (it's low and close, where speed
# shows), and the sign-off gives some back, since the path curls tighter the nearer the core it ends.
# Third pass (Nick: the hops belong on the drop): the drop is the fastest stretch now, the camera chasing the run's
# light low over the arm; the request's route is lit below it as it rises, so it flies slower there.
SPEED = [(0.0, 0.82), (1.3, 0.56), (4.0, 0.52), (4.3, 1.0), (4.9, 1.5), (7.8, 1.45), (8.8, 0.95), (10.3, 0.5),
         (11.9, 0.48), (12.5, 0.9), (13.4, 0.5), (15.3, 0.45), (16.2, 0.9), (18.4, 0.9), (19.6, 0.75), (21.4, 0.42),
         (24.9, 0.3)]
_tv, _v = smooth_curve(SPEED, 0.28)
_sv = np.concatenate([[0], np.cumsum((_v[1:] + _v[:-1]) / 2 * np.diff(_tv))])
_sv -= np.interp(0.0, _tv, _sv)
S_START = 0.0                                    # where on the path t = 0 sits: the rim


def s_at(t):
    return S_START + float(np.interp(t, _tv, _sv))


# Height above the disc's plane. Low in the arm's own gas for the open and the hops, up over the disc while the
# map lights, and up and away for the sign-off, looking down at the route.
HEIGHT = [(0.0, 0.46), (4.2, 0.46), (7.9, 0.5), (9.2, 1.6), (9.8, 1.5), (10.8, 1.0), (12.2, 0.85), (13.9, 0.9),
          (15.6, 1.35), (17.6, 1.9), (19.6, 2.5), (21.4, 3.3), (24.9, 4.6)]
_th_t, _h = smooth_curve(HEIGHT, 0.4)


def height_at(t):
    return float(np.interp(t, _th_t, _h))


def cam_pos(t):
    xy = path_xy(s_at(t))
    return np.array([xy[0], xy[1], height_at(t)])


# ---------------------------------------------------------------- the cast, placed along the way

def on_path(t, ahead=0.0, side=0.0, z=0.0):
    """A point on the path where the camera will be at time t (plus `ahead` along it), `side` to its left."""
    s = s_at(t) + ahead
    xy = path_xy(s) + left_of(path_dir(s)) * side
    return [float(xy[0]), float(xy[1]), z]


CAST = {
    # The drop's run: each star is about 1.3 ahead as the light leaves it, so the light leads and the camera chases,
    # passing over each star a beat or two after its hop. Alternate sides, so every hop crosses the camera's line.
    "Velvet Static": on_path(CHASE[0] + 0.85, side=-0.24, z=-0.04),
    "Dovetail": on_path(CHASE[1] + 0.85, side=0.24, z=0.02),
    "Iron Bloom": on_path(CHASE[2] + 0.85, side=-0.24, z=-0.03),
    "Overpass": on_path(CHASE[3] + 0.85, side=0.24, z=0.03),
    "Signal Fire": on_path(CHASE[3] + 2 * BEAT + 0.85, side=-0.2, z=0.0),
    # Booth: Tidewater is below and ahead as Booth comes up; the hop to Glasshouse bends right, round the arm.
    "Tidewater": on_path(tMix + 0.6, ahead=1.3, side=0.5, z=0.05),
    # Glasshouse is far enough on that the request's route can leave it in frame, the camera slowing while it's typed.
    "Glasshouse": on_path(tMix + 1.8, ahead=1.9, side=-0.35, z=0.1),
    # The route, lit below and ahead of the camera as it rises: wider apart than the run, so it reads from above.
    "Night Ferry": on_path(HOPS[0] + HOP_LEN, ahead=2.0, side=0.45, z=-0.05),
    "Ferris Wheel": on_path(HOPS[1] + HOP_LEN, ahead=2.3, side=-0.4, z=0.03),
    "Satellite Hearts": on_path(HOPS[2] + HOP_LEN, ahead=2.9, side=0.3, z=-0.02),
}
ROUTE = ["Glasshouse", "Night Ferry", "Ferris Wheel", "Satellite Hearts"]

# ---------------------------------------------------------------- the stars

rng = np.random.default_rng(20261130)


def disc_sample(n, arm_sigma, z_sigma, rmin=2.0, rmax=R_DISC, arm_frac=0.8, g=None):
    """n points on the disc: most on the arms (a Gaussian in arm phase), the rest spread, denser inward."""
    rng_ = g or rng
    out = []
    while len(out) < n:
        r = rmin + (rmax - rmin) * (rng_.random() ** 0.8)
        th = rng_.random() * 2 * math.pi
        x, y = r * math.cos(th), r * math.sin(th)
        ph = arm_phase(x, y)
        on_arm = math.exp(-0.5 * (ph * r / arm_sigma) ** 2)
        if rng_.random() < arm_frac * on_arm + (1 - arm_frac) * 0.35:
            z = rng_.normal(0, z_sigma * (1 + 0.6 * math.exp(-r / 3)))
            out.append((x, y, z))
    return np.array(out)


def songs():
    pts = disc_sample(150, arm_sigma=0.9, z_sigma=0.12, rmin=3.0, rmax=11.8, arm_frac=0.85)
    cast_xy = np.array([c[:2] for c in CAST.values()])
    # Keep the story's neighbourhood clear, so no stranger sits on a hop or under a nameplate.
    keep = [p for p in pts if np.min(np.linalg.norm(cast_xy - p[:2], axis=1)) > 0.7]
    # And keep the path's own corridor open: nothing the camera would fly through.
    corridor = np.array([path_xy(s) for s in np.linspace(0, PATH_LEN, 400)])
    keep = [p for p in keep if np.min(np.linalg.norm(corridor - p[:2], axis=1)) > 0.32 or abs(p[2]) > 0.5]
    by_key = {}
    for title, artist, key, _ in DEMO:
        by_key.setdefault(key, []).append((title, artist))
    used = {}
    out = []
    for p in keep:
        ring = "A" if rng.random() < 0.6 else "B"
        key = wash_key(p[0], p[1], ring)
        choices = by_key.get(key) or by_key.get(key[:-1] + ("B" if ring == "A" else "A")) or [("", "")]
        k = used.get(key, 0)
        used[key] = k + 1
        title, artist = choices[k % len(choices)]
        out.append(dict(p=[float(v) for v in p], key=key, name=title, artist=artist, role="", br=float(0.55 + 0.45 * rng.random())))
    for title, p in CAST.items():
        artist, key = next((a, k) for t, a, k, _ in DEMO if t == title)
        out.append(dict(p=p, key=key, name=title, artist=artist, role="cast", br=1.0))
    bpm = {t: b for t, _, _, b in DEMO}
    for s in out:
        s["col"] = KEY.get(s["key"].replace("B", "A"), "#FFFFFF")
        s["bpm"] = bpm.get(s["name"], 124)
    return out


def dust(n=26000, thick=0):
    pts = disc_sample(n, arm_sigma=1.1, z_sigma=0.16, rmin=0.4, rmax=R_DISC + 0.8, arm_frac=0.72)
    # The bulge: a dense round swarm at the core.
    m = n // 7
    rb = np.abs(rng.normal(0, 1.4, m)) + 0.05
    th = rng.random(m) * 2 * math.pi
    ph = np.arccos(rng.uniform(-1, 1, m))
    bulge = np.stack([rb * np.sin(ph) * np.cos(th), rb * np.sin(ph) * np.sin(th), rb * np.cos(ph) * 0.45], axis=1)
    pts = np.concatenate([pts, bulge])
    corridor = np.array([[*path_xy(s), height_at(t)] for t in np.linspace(0, DUR, 300) for s in [s_at(t)]])
    out = []
    for p in pts:
        # Nothing within a hand's reach of the lens: a dot that close would cross the frame in a frame.
        if np.min(np.linalg.norm(corridor - p, axis=1)) < 0.09:
            continue
        t = wheel_t(p[0], p[1])
        out.append([round(float(p[0]), 4), round(float(p[1]), 4), round(float(p[2]), 4), round(t, 4),
                    round(float(rng.random() ** 2.2), 3)])
    # A thicker, sparser layer the camera flies inside, so dust passes above it as well as below and speed shows
    # across the whole height of the frame. Its own random stream, so the map's lines don't change with it.
    g = np.random.default_rng(20261201)
    for p in disc_sample(thick, arm_sigma=1.4, z_sigma=0.6, rmin=1.0, rmax=R_DISC + 0.5, arm_frac=0.6, g=g) if thick else []:
        if np.min(np.linalg.norm(corridor - p, axis=1)) < 0.12:
            continue
        out.append([round(float(p[0]), 4), round(float(p[1]), 4), round(float(p[2]), 4), round(wheel_t(p[0], p[1]), 4),
                    round(float(g.random() ** 1.5), 3)])
    return out


def lines(stars):
    """The map's lines: each star to one or two neighbours on its arm, the story's hops always among them."""
    P = np.array([s["p"] for s in stars])
    name_at = {s["name"]: i for i, s in enumerate(stars) if s["role"] == "cast"}
    gold = {(name_at["Tidewater"], name_at["Glasshouse"])}
    route = {(name_at[a], name_at[b]) for a, b in list(zip(ROUTE, ROUTE[1:])) + list(zip(RUN, RUN[1:]))}
    edges = set()
    for i in range(len(P)):
        d = np.linalg.norm(P - P[i], axis=1)
        d[i] = 1e9
        for j in np.argsort(d)[: 1 + (rng.random() < 0.55)]:
            if d[j] < 2.8:
                a, b = sorted((i, int(j)))
                edges.add((a, b))
    for a, b in gold | route:
        edges.discard(tuple(sorted((a, b))))
    v = P[name_at["Velvet Static"]]
    out = []
    for a, b in sorted(edges):
        mid = (P[a] + P[b]) / 2
        # The map traces out from the saved hop the moment it lands: a wave across the disc, 3.4 units a second.
        out.append(dict(a=a, b=b, on=round(tDrop + 0.3 + float(np.linalg.norm(mid - v)) / 3.4, 3), kind="map"))
    out.append(dict(a=name_at["Tidewater"], b=name_at["Glasshouse"], on=round(tMix, 3), dur=0.3, kind="gold"))
    # The run and the route light in their keys' colours, with the light running them (sky.py).
    for k, (a, b) in enumerate(zip(RUN, RUN[1:])):
        out.append(dict(a=name_at[a], b=name_at[b], on=round(CHASE[k], 3), dur=HOP_LEN, kind="run"))
    for k, (a, b) in enumerate(zip(ROUTE, ROUTE[1:])):
        out.append(dict(a=name_at[a], b=name_at[b], on=round(HOPS[k], 3), dur=HOP_LEN, kind="route"))
    return out


# ---------------------------------------------------------------- the camera's eye

def blend_track(t, track):
    """A list of (t0, t1, point, weight) holds: crossfaded with smoothsteps, so the eye never jumps."""
    tot_w, acc = 0.0, np.zeros(3)
    best = 0.0
    for t0, t1, pt, w, fade in track:
        a = np.clip((t - (t0 - fade)) / fade, 0, 1) if fade > 0 else float(t >= t0)
        b = np.clip(((t1 + fade) - t) / fade, 0, 1) if fade > 0 else float(t <= t1)
        k = a * a * (3 - 2 * a) * b * b * (3 - 2 * b)
        if k <= 0:
            continue
        p = pt(t) if callable(pt) else np.array(pt)
        acc += k * w * p
        tot_w += k * w
        best = max(best, k * w)
    if tot_w <= 0:
        return None, 0.0
    return acc / tot_w, min(1.0, best)


def light_at(t, names, times):
    """Where a run's light is: on the star it last landed on, or between the stars of the hop under way."""
    P = [np.array(CAST[n]) for n in names]
    for k, t0 in enumerate(times):
        if t < t0:
            return P[k]
        if t < t0 + HOP_LEN:
            u = (t - t0) / HOP_LEN
            return P[k] + (P[k + 1] - P[k]) * u * u * (3 - 2 * u)
    return P[-1]


def smoothed(fn, t, sigma=0.3, n=13):
    ts = np.linspace(-2 * sigma, 2 * sigma, n)
    w = np.exp(-0.5 * (ts / sigma) ** 2)
    return sum(wi * fn(t + ti) for wi, ti in zip(w, ts)) / w.sum()


C = {k: np.array(v) for k, v in CAST.items()}


def glide(keys):
    """A point that glides through (t, point) keys, smoothstepped between each pair, and holds at either end."""
    def at(t):
        if t <= keys[0][0]:
            return np.array(keys[0][1])
        for (t0, p0), (t1, p1) in zip(keys, keys[1:]):
            if t <= t1:
                u = (t - t0) / (t1 - t0)
                u = u * u * (3 - 2 * u)
                return np.array(p0) + (np.array(p1) - np.array(p0)) * u
        return np.array(keys[-1][1])
    return at


# What the eye holds, when, how strongly (0 is "straight down the path"), and how long each crossfade takes. Few
# holds, long ones, and the subject glides from star to star inside a hold instead of a new hold cutting in: every
# change of hold swung the look off the path and back, which read as wobble.
TG = C["Tidewater"] * 0.6 + C["Glasshouse"] * 0.4
# The run's light, smoothed over a third of a second: the eye leans toward where the light is going, and the gimbal's
# smoothing takes out the side to side of each hop, so the camera holds a line while the light crosses the frame.
# The route's eye glides from star to star ahead of its light, so the whole route lies in the frame below.
RUN_EYE = lambda t: smoothed(lambda u: light_at(u, RUN, CHASE), t, sigma=0.35)
EYE = [
    (-1.0, CHASE[3] + 1.4, RUN_EYE, 0.5, 0.6),
    (tBooth - 0.4, tReq + 0.4, glide([(tMix, TG), (tMix + 0.9, C["Glasshouse"])]), 0.8, 0.7),
    (tReq + 0.4, HOPS[2] + 0.6, glide([(tReq + 0.4, (C["Glasshouse"] + C["Night Ferry"]) / 2), (HOPS[0] + 0.5, C["Night Ferry"]),
                                        (HOPS[1] + 0.5, C["Ferris Wheel"]), (HOPS[2] + 0.6, C["Satellite Hearts"])]), 0.6, 0.7),
    # The sign-off holds the last star only while it's ahead: once the camera is over it the look would have to
    # spin to keep it, so it lets go and flies on.
    (HOPS[2] + 0.6, 21.9, C["Satellite Hearts"], 0.75, 0.8),
]
# The gimbal's own tilt below the horizon when the eye is free, degrees: level for the open, down over the disc while
# it lights, down hard at the end so the route lies under the logo.
TILT = [(0.0, 7.0), (4.3, 8.0), (7.8, 11.0), (9.0, 30.0), (9.8, 27.0), (10.6, 18.0), (13.9, 16.0), (15.6, 30.0),
        (18.4, 38.0), (20.0, 44.0), (22.0, 56.0), (24.9, 58.0)]
_tt, _tilt = smooth_curve(TILT, 0.45)

# Aim below the subject when the app's type sits under it, so the stars it's about stay in the open sky above.
BIAS = [(0.0, 0.0), (tBooth - 0.8, 0.0), (tBooth, 11.0), (tRoute - 0.3, 11.0), (tRoute + 0.5, 0.0), (DUR + 1, 0.0)]
_tb, _bias = smooth_curve(BIAS, 0.35)

FOV = [(0.0, 62.0), (4.2, 62.0), (5.0, 68.0), (7.8, 66.0), (9.2, 63.0), (10.5, 60.0), (15.8, 62.0), (18.4, 62.0),
       (21.0, 60.0), (24.9, 58.0)]
_tf, _fov = smooth_curve(FOV, 0.5)


def unit(v):
    return v / np.linalg.norm(v)


def heading(t, dt=0.25):
    """Where the camera is going, horizontally, smoothed over half a second."""
    acc = np.zeros(2)
    for k in np.linspace(-0.25, 0.25, 9):
        d = cam_pos(t + k + dt)[:2] - cam_pos(t + k - dt)[:2]
        acc += d / max(np.linalg.norm(d), 1e-9)
    return unit(acc)


def ang_wrap(a):
    return math.atan2(math.sin(a), math.cos(a))


def eye(t):
    """Yaw (from +x, CCW) and pitch (up positive) of the look, before bank."""
    pos = cam_pos(t)
    h = heading(t)
    yaw0 = math.atan2(h[1], h[0])
    pitch0 = -math.radians(float(np.interp(t, _tt, _tilt)))
    sub, w = blend_track(t, EYE)
    bias = -math.radians(float(np.interp(t, _tb, _bias)))
    if sub is None:
        return yaw0, pitch0 + bias
    # Looking steeply down, a turn of the look spins the whole frame, so for the sign-off the last star only tilts
    # the look down to it; the heading keeps the turn.
    w_yaw = w * float(np.interp(t, [HOPS[2] + 0.4, HOPS[2] + 1.8], [1.0, 0.3]))
    d = sub - pos
    yaw_s = math.atan2(d[1], d[0])
    pitch_s = math.atan2(d[2], math.hypot(d[0], d[1]))
    dy = ang_wrap(yaw_s - yaw0)
    dy = max(-math.radians(38), min(math.radians(38), dy))   # the subject is always ahead: never a look back
    return yaw0 + w_yaw * dy, pitch0 + w * (pitch_s - pitch0) + bias


def frame_cams():
    ts = np.arange(N) / FPS
    yaw = np.unwrap(np.array([eye(t)[0] for t in ts]))
    pitch = np.array([eye(t)[1] for t in ts])
    # Bank into turns as a flier does: from the turn rate and the speed, committed, never more than 14 degrees.
    hd = np.unwrap(np.array([math.atan2(*heading(t)[::-1]) for t in ts]))
    rate = np.gradient(hd, 1 / FPS)
    speed = np.array([np.linalg.norm(cam_pos(t + 0.02)[:2] - cam_pos(t - 0.02)[:2]) / 0.04 for t in ts])
    bank = np.clip(-0.75 * rate * speed, -math.radians(14), math.radians(14))
    # A heavier gimbal: half a second of smoothing on every axis, so the look commits to a line and holds it.
    for arr in (yaw, pitch, bank):
        k = 15
        g = np.exp(-0.5 * (np.arange(-3 * k, 3 * k + 1) / k) ** 2)
        g /= g.sum()
        arr[:] = np.convolve(np.pad(arr, 3 * k, mode="edge"), g, mode="valid")
    cams = []
    for i, t in enumerate(ts):
        f = np.array([math.cos(pitch[i]) * math.cos(yaw[i]), math.cos(pitch[i]) * math.sin(yaw[i]), math.sin(pitch[i])])
        right = unit(np.cross(f, [0, 0, 1]))
        up = np.cross(right, f)
        up = up * math.cos(bank[i]) + right * math.sin(bank[i])
        pos = cam_pos(t)
        cams.append(dict(t=round(float(t), 4), pos=[round(float(v), 5) for v in pos], f=[round(float(v), 6) for v in f],
                         up=[round(float(v), 6) for v in up], fov=round(float(np.interp(t, _tf, _fov)), 3)))
    return cams


# ---------------------------------------------------------------- focus: the lens is the transition

# When the app is on screen the lens pulls to the glass and the sky goes to soft discs behind it; when it's gone the
# lens finds the story's star again. Focus distance in units, as a blend of "on the subject" and "near".
NEAR = [(tSheet - 0.25, tDrop - 0.06, 1.0), (tBooth + 0.1, tMix + 0.1, 1.0), (tReq + 0.1, tRoute - 0.15, 1.0),
        (tButton - 0.05, DUR + 1, 0.3)]


def focus(t, cam):
    sub, w = blend_track(t, EYE)
    pos = np.array(cam["pos"])
    far = np.linalg.norm(sub - pos) if sub is not None else 6.0
    near_k = 0.0
    for t0, t1, k in NEAR:
        a = np.clip((t - t0) / 0.3, 0, 1)
        b = np.clip((t1 - t) / 0.22, 0, 1)
        a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
        near_k = max(near_k, min(a, b) * k)
    # A near focus is the glass, a hand's width off the lens: everything in the sky goes soft.
    return float(far * (1 - near_k) + 0.12 * near_k), float(near_k)


# ---------------------------------------------------------------- out

def build():
    stars = songs()
    cams = frame_cams()
    for c in cams:
        fd, nk = focus(c["t"], c)
        c["focus"] = round(fd, 4)
        c["soft"] = round(nk, 4)
    return dict(
        fps=FPS, frames=N, duration=DUR,
        beats=dict(sheet=tSheet, save=tSave, drop=tDrop, booth=tBooth, mix=tMix, req=tReq, route=tRoute,
                   button=tButton, card=tCard, chase=CHASE, hops=HOPS, hopLen=HOP_LEN),
        galaxy=dict(radius=R_DISC, arms=ARMS, wind=WIND, r0=R0, phase=PHASE, wheelOffset=WHEEL_OFFSET, keys=[KEY[f"{k}A"] for k in range(1, 13)]),
        run=RUN, route=ROUTE, cams=cams, stars=stars, dust=dust(thick=int(os.environ.get("THICK", "16000"))), lines=lines(stars),
    )


def probe():
    cams = frame_cams()
    P = np.array([c["pos"] for c in cams])
    F = np.array([c["f"] for c in cams])
    v = np.gradient(P, 1 / FPS, axis=0)
    sp = np.linalg.norm(v, axis=1)
    # Forward only: the camera's travel never turns back on itself, and it never moves against where it looks.
    hv = v[:, :2] / np.maximum(np.linalg.norm(v[:, :2], axis=1, keepdims=True), 1e-9)
    back = [i for i in range(1, N) if np.dot(hv[i], hv[i - 1]) < 0.0]
    fh = F[:, :2] / np.maximum(np.linalg.norm(F[:, :2], axis=1, keepdims=True), 1e-9)
    against = [i for i in range(N) if np.dot(hv[i], fh[i]) < 0.5]
    turn = np.degrees(np.arccos(np.clip(np.sum(F[1:] * F[:-1], axis=1), -1, 1))) * FPS
    print(f"path {PATH_LEN:.1f} units; flown {s_at(DUR) - s_at(0):.1f}")
    print(f"speed {sp.min():.2f} to {sp.max():.2f} u/s; look turns at most {turn.max():.1f} deg/s (frame {int(turn.argmax())})")
    print(f"reversals of travel: {len(back)}; frames looking more than 60 deg off the travel: {len(against)}")
    for name, p in CAST.items():
        d = np.linalg.norm(P - np.array(p), axis=1)
        i = int(d.argmin())
        print(f"  {name:18s} closest {d[i]:.2f} u at {i / FPS:5.2f} s")
    for t in np.arange(0, DUR, 1.0):
        i = int(t * FPS)
        print(f"  t {t:4.1f}  pos {P[i].round(2)}  speed {sp[i]:.2f}  tilt {math.degrees(math.asin(F[i][2])):6.1f}")


if __name__ == "__main__":
    if "--probe" in sys.argv:
        probe()
        sys.exit(0)
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "video", "flight.json")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    data = build()
    with open(out, "w") as fh:
        json.dump(data, fh, separators=(",", ":"))
    # The film's UI reads songs in the storyboards' scene shape (Tools/video/film/kit.swift): the same stars.
    st = data["stars"]
    idx = {x["name"]: i for i, x in enumerate(st) if x["role"] == "cast"}
    songs = [dict(p=x["p"], col=x["col"], name=x["name"], artist=x["artist"], key=x["key"], bpm=x["bpm"], slug="",
                  keyCol=x["col"]) for x in st]
    scene = dict(songs=songs, dust=[], clouds=[], edges=[[l["a"], l["b"]] for l in data["lines"] if l["kind"] == "map"],
                 cast=dict(velvet=idx["Velvet Static"], dove=idx["Dovetail"], tide=idx["Tidewater"],
                           path=[idx[n] for n in ROUTE], tryNext=[], set=[]),
                 keys={}, gold="#F6BE45", covers="")
    with open(os.path.join(os.path.dirname(out), "flight-scene.json"), "w") as fh:
        json.dump(scene, fh, separators=(",", ":"))
    print(f"flight: {len(data['cams'])} frames, {len(data['stars'])} stars, {len(data['dust'])} dust, {len(data['lines'])} lines")
