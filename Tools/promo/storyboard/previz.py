#!/usr/bin/env python3
"""Previz frames for the merged storyboards (2026-11-29): the trailer, the social cut and their end cards, as stills
of one 3D disc galaxy in the Star Map's language.

    python3 -I Tools/promo/storyboard/previz.py          # writes build/promo/previz/*.png, read by board.swift

Nick's brief for the ads: 3D, a disc-shaped nebula galaxy like the Star Map, star glow, colour and bloom, dynamic
camera moves, and no phone screens at all. So every frame here is the galaxy: key-coloured stars with their glow, the
lines between them (every mix you've played), soft clouds tinted by their songs' keys, and the gold hop. The app's
ideas happen as events in that space (a request lit across the disc, a route found, Now and Up Next), not as screens.

These are boards, not renders: a perspective projection drawn as SVG with soft gradients, so the camera, the
composition and the event of each panel can be judged. The Eevee previews come once Nick approves the boards.
The look follows the trailer look-dev (Tools/promo/blender/lookdev.py, build/promo/lookdev-sheet.png).
"""
import math
import os
import random
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, os.path.join(ROOT, "Tools", "icon"))
import round2 as r2  # noqa: E402  (Starhop's key palette, night and gold)

OUT = os.path.join(ROOT, "build", "promo", "previz")
BADGE = os.path.join(ROOT, "docs", "marketing", "store", "badges", "app-store-black.svg")
GOLD = r2.GOLD
NS = 'xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"'


# --- Vectors ---------------------------------------------------------------------------------------------------

def add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def mul(a, k): return (a[0] * k, a[1] * k, a[2] * k)
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def norm(a): return math.sqrt(dot(a, a))
def unit(a): return mul(a, 1 / norm(a))
def lerp(a, b, t): return add(a, mul(sub(b, a), t))


# --- The galaxy: one disc, two arms, the key wheel running round it ----------------------------------------------

# The keys round the disc, as the Star Map's clouds are tinted by their songs' keys: the whole wheel, once round the
# galaxy. Nick, on the first previz: "I like the color wash, it's nice. We can carry that forward." (2026-11-29)
ROUND = list(range(1, 13))


def key_at(theta, table=None):
    table = table or r2.KEY_A
    k = (theta / (2 * math.pi)) % 1.0 * len(ROUND)
    i = int(k) % len(ROUND)
    return r2.mix(table[ROUND[i]], table[ROUND[(i + 1) % len(ROUND)]], k - int(k))


def deep_at(theta):
    return key_at(theta, r2.KEY_DEEP)


class Galaxy:
    def __init__(self, seed=29):
        rnd = random.Random(seed)
        pitch = 1 / math.tan(math.radians(17))

        def arm_angle(r, k):
            return k * math.pi + pitch * math.log(r / 1.1)

        self.dust = []      # (point, colour, brightness)
        for _ in range(2600):
            r = min(11.5, 0.4 + rnd.expovariate(1 / 3.6))
            if rnd.random() < 0.72:
                th = arm_angle(r, rnd.randrange(2)) + rnd.gauss(0, 0.32)
            else:
                th = rnd.random() * 2 * math.pi
            z = rnd.gauss(0, 0.10 + 0.25 * math.exp(-r / 2.0))
            self.dust.append(((r * math.cos(th), r * math.sin(th), z), key_at(th), 0.35 + 0.65 * rnd.random()))
        self.songs = []     # (point, colour)
        while len(self.songs) < 150:
            r = 1.8 + rnd.random() * 8.8
            th = arm_angle(r, rnd.randrange(2)) + rnd.gauss(0, 0.42)
            p = (r * math.cos(th), r * math.sin(th), rnd.gauss(0, 0.13))
            if all(norm(sub(p, q)) > 0.55 for q, _ in self.songs):
                self.songs.append((p, key_at(th + rnd.gauss(0, 0.25))))
        self.clouds = []    # (centre, radius, colour, opacity)
        for _ in range(150):
            r = 0.8 + rnd.random() * 10.2
            th = arm_angle(r, rnd.randrange(2)) + rnd.gauss(0, 0.28)
            self.clouds.append(((r * math.cos(th), r * math.sin(th), rnd.gauss(0, 0.12)), 0.9 + rnd.random() * 1.9,
                                r2.mix(deep_at(th), key_at(th), 0.25 + 0.35 * rnd.random()), 0.10 + 0.12 * rnd.random()))
        self.clouds.append(((0, 0, 0), 2.6, "#B8A8FF", 0.22))
        self.clouds.append(((0, 0, 0), 1.2, "#F4E6FF", 0.20))
        # The lines: each song to its nearest neighbours, the way a library's mixes join songs that sit close.
        edges = set()
        for i, (p, _) in enumerate(self.songs):
            near = sorted(range(len(self.songs)), key=lambda j: norm(sub(p, self.songs[j][0])))[1:5]
            for j in near:
                if norm(sub(p, self.songs[j][0])) < 3.0:
                    edges.add((min(i, j), max(i, j)))
        # One library, one sky: join any island to its nearest neighbour so every song can be reached.
        n = len(self.songs)
        root = list(range(n))

        def find(k):
            while root[k] != k:
                root[k] = root[root[k]]
                k = root[k]
            return k
        for i, j in edges:
            root[find(i)] = find(j)
        while len({find(k) for k in range(n)}) > 1:
            c = find(0)
            inside = [k for k in range(n) if find(k) == c]
            outside = [k for k in range(n) if find(k) != c]
            i, j = min(((i, j) for i in inside for j in outside),
                       key=lambda e: norm(sub(self.songs[e[0]][0], self.songs[e[1]][0])))
            edges.add((min(i, j), max(i, j)))
            root[find(i)] = find(j)
        self.edges = sorted(edges)

    def nearest_song(self, r, deg):
        th = math.radians(deg)
        p = (r * math.cos(th), r * math.sin(th), 0)
        return min(range(len(self.songs)), key=lambda i: norm(sub(self.songs[i][0], p)))

    def path(self, a, b):
        """The shortest way along the lines from song a to song b (Dijkstra on line length)."""
        adj = {i: [] for i in range(len(self.songs))}
        for i, j in self.edges:
            d = norm(sub(self.songs[i][0], self.songs[j][0]))
            adj[i].append((j, d))
            adj[j].append((i, d))
        dist, prev, todo = {a: 0.0}, {}, {a}
        while todo:
            c = min(todo, key=lambda k: dist[k])
            todo.discard(c)
            if c == b:
                break
            for n, d in adj[c]:
                if dist[c] + d < dist.get(n, 1e9):
                    dist[n], prev[n] = dist[c] + d, c
                    todo.add(n)
        out = [b]
        while out[-1] != a:
            out.append(prev[out[-1]])
        return out[::-1]


# --- The camera --------------------------------------------------------------------------------------------------

class Cam:
    def __init__(self, pos, look, fov=40.0, w=960, h=540, roll=0.0, shift=None, raise_tall=True):
        dist = norm(sub(look, pos))
        if raise_tall and h > w and math.asin(max(-1.0, min(1.0, (pos[2] - look[2]) / dist))) < math.radians(28):
            # A tall frame from a low camera looks down more steeply, so the disc fills its height rather than a
            # band across it. Wide views of the whole galaxy keep their distance.
            pos = add(pos, (0, 0, 0.5 * dist))
        self.pos, self.w, self.h = pos, w, h
        self.shift = (0.1 if h > w else 0.0) if shift is None else shift
        f = unit(sub(look, pos))
        up = (0, 0, 1) if abs(f[2]) < 0.98 else (0, 1, 0)
        r = unit(cross(f, up))
        u = cross(r, f)
        c, s = math.cos(roll), math.sin(roll)
        self.f, self.r, self.u = f, add(mul(r, c), mul(u, s)), add(mul(u, c), mul(r, -s))
        self.focal = (h / 2) / math.tan(math.radians(fov) / 2)

    def project(self, p):
        d = sub(p, self.pos)
        z = dot(d, self.f)
        if z < 0.05:
            return None
        return (self.w / 2 + dot(d, self.r) / z * self.focal, self.h * (0.5 + self.shift) - dot(d, self.u) / z * self.focal, z)

    def ellipse(self, c, radii):
        """A soft ellipsoid's outline on screen: the projection's Jacobian applied to its axes. Returns the centre
        and a 2x2 matrix that maps the unit circle onto it, or None."""
        pc = self.project(c)
        if pc is None:
            return None
        cols = []
        for axis, rad in zip(((1, 0, 0), (0, 1, 0), (0, 0, 1)), radii):
            e = 1e-3
            q = self.project(add(c, mul(axis, e)))
            if q is None:
                return None
            cols.append(((q[0] - pc[0]) / e * rad, (q[1] - pc[1]) / e * rad))
        # Covariance of the three projected axes, then its square root (the ellipse).
        sxx = sum(a[0] * a[0] for a in cols)
        syy = sum(a[1] * a[1] for a in cols)
        sxy = sum(a[0] * a[1] for a in cols)
        tr, det = sxx + syy, sxx * syy - sxy * sxy
        disc = math.sqrt(max(0.0, tr * tr / 4 - det))
        l1, l2 = tr / 2 + disc, max(1e-9, tr / 2 - disc)
        ang = 0.5 * math.atan2(2 * sxy, sxx - syy)
        a, b = math.sqrt(l1), math.sqrt(l2)
        ca, sa = math.cos(ang), math.sin(ang)
        return pc, (a * ca, a * sa, -b * sa, b * ca)


# --- Drawing -----------------------------------------------------------------------------------------------------

class Frame:
    def __init__(self, cam):
        self.cam, self.defs, self.body, self.n = cam, [], [], 0

    def gid(self, kind):
        self.n += 1
        return f"{kind}{self.n}"

    def soft(self, c, radii, colour, opacity, core=None):
        e = self.cam.ellipse(c, radii)
        if e is None:
            return
        (x, y, z), (a, b, cc, d) = e
        if max(abs(a), abs(b), abs(cc), abs(d)) > 4 * self.cam.w or z < 0.3:
            return
        g = self.gid("g")
        mid = core or colour
        self.defs.append(f'<radialGradient id="{g}"><stop offset="0" stop-color="{mid}" stop-opacity="{opacity:.3f}"/>'
                         f'<stop offset="0.45" stop-color="{colour}" stop-opacity="{opacity * 0.45:.3f}"/>'
                         f'<stop offset="1" stop-color="{colour}" stop-opacity="0"/></radialGradient>')
        self.body.append(f'<circle r="1" fill="url(#{g})" transform="matrix({a:.2f} {b:.2f} {cc:.2f} {d:.2f} '
                         f'{x:.1f} {y:.1f})"/>')

    def glow_dot(self, p, size, colour, glow=5.0, bright=1.0, hot=True):
        q = self.cam.project(p)
        if q is None:
            return None
        x, y, z = q
        r = max(0.7, min(5.5, size * self.cam.focal / z))
        g = self.gid("s")
        core = "#FFFFFF" if hot else r2.mix(colour, "#FFFFFF", 0.5)
        self.defs.append(f'<radialGradient id="{g}"><stop offset="0" stop-color="{core}" stop-opacity="{bright:.2f}"/>'
                         f'<stop offset="0.16" stop-color="{r2.mix(colour, "#FFFFFF", 0.55)}" '
                         f'stop-opacity="{0.8 * bright:.2f}"/>'
                         f'<stop offset="0.4" stop-color="{colour}" stop-opacity="{0.28 * bright:.2f}"/>'
                         f'<stop offset="1" stop-color="{colour}" stop-opacity="0"/></radialGradient>')
        self.body.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r * glow:.1f}" fill="url(#{g})"/>')
        return x, y, r

    def line(self, a, b, colour, width, opacity, dash=None, glow=0.0):
        pa, pb = self.cam.project(a), self.cam.project(b)
        if pa is None or pb is None:
            return
        w = max(0.35, min(2.2, width * self.cam.focal / ((pa[2] + pb[2]) / 2)))
        extra = f' stroke-dasharray="{w * 3:.1f} {w * 2.4:.1f}"' if dash else ""
        if glow:
            self.body.append(f'<line x1="{pa[0]:.1f}" y1="{pa[1]:.1f}" x2="{pb[0]:.1f}" y2="{pb[1]:.1f}" '
                             f'stroke="{colour}" stroke-width="{w * 5:.1f}" stroke-opacity="{opacity * glow:.2f}" '
                             f'stroke-linecap="round" filter="url(#blur)"/>')
        self.body.append(f'<line x1="{pa[0]:.1f}" y1="{pa[1]:.1f}" x2="{pb[0]:.1f}" y2="{pb[1]:.1f}" stroke="{colour}" '
                         f'stroke-width="{w:.2f}" stroke-opacity="{opacity:.2f}" stroke-linecap="round"{extra}/>')

    def curve(self, pts, colour, width, opacity, glow=0.6):
        proj = [self.cam.project(p) for p in pts]
        proj = [q for q in proj if q is not None]
        if len(proj) < 2:
            return
        d = "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y, _ in proj)
        zs = sum(q[2] for q in proj) / len(proj)
        w = max(1.8, min(3.6, width * self.cam.focal / zs))
        if glow:
            self.body.append(f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{w * 4:.1f}" '
                             f'stroke-opacity="{opacity * glow:.2f}" stroke-linecap="round" filter="url(#blur)"/>')
        self.body.append(f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{w:.2f}" '
                         f'stroke-opacity="{opacity:.2f}" stroke-linecap="round"/>')

    def ring(self, p, px, colour="#FFFFFF", opacity=0.85, width=1.4):
        q = self.cam.project(p)
        if q is None:
            return
        self.body.append(f'<circle cx="{q[0]:.1f}" cy="{q[1]:.1f}" r="{px:.1f}" fill="none" stroke="{colour}" '
                         f'stroke-width="{width}" stroke-opacity="{opacity}"/>')

    def svg(self, dim=0.0, spot=None, vignette=0.55):
        w, h = self.cam.w, self.cam.h
        over = ""
        if spot is not None:
            q = self.cam.project(spot[0])
            if q is not None:
                over += (f'<radialGradient id="spot" gradientUnits="userSpaceOnUse" cx="{q[0]:.0f}" cy="{q[1]:.0f}" '
                         f'r="{spot[1] * w:.0f}"><stop offset="0" stop-color="#000" stop-opacity="0"/>'
                         f'<stop offset="0.35" stop-color="#000" stop-opacity="0.2"/>'
                         f'<stop offset="1" stop-color="#000" stop-opacity="0.88"/></radialGradient>')
        defs = ('<filter id="blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/>'
                '</filter>'
                f'<radialGradient id="vig" cx="0.5" cy="0.5" r="0.75"><stop offset="0.55" stop-color="#000" '
                f'stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="{vignette}"/></radialGradient>'
                + over + "".join(self.defs))
        top = f'<rect width="{w}" height="{h}" fill="url(#vig)"/>'
        if dim:
            top += f'<rect width="{w}" height="{h}" fill="#000" fill-opacity="{dim}"/>'
        if spot is not None and over:
            top += f'<rect width="{w}" height="{h}" fill="url(#spot)"/>'
        return (f'<svg {NS} width="{w}" height="{h}" viewBox="0 0 {w} {h}"><defs>{defs}</defs>'
                f'<rect width="{w}" height="{h}" fill="#03050B"/>{"".join(self.body)}{top}</svg>')


def hop_points(a, b, lift=0.32, n=28):
    """The gold hop from a to b: an arc that lifts off the disc, as the Star Map's hop does."""
    mid = add(lerp(a, b, 0.5), (0, 0, lift * norm(sub(b, a))))
    return [add(add(mul(a, (1 - t) ** 2), mul(mid, 2 * (1 - t) * t)), mul(b, t * t)) for t in (i / n for i in range(n + 1))]


# --- A scene: what's lit, where the camera is ---------------------------------------------------------------------

G = Galaxy()
A = G.nearest_song(6.8, 215)          # the song you're on


def far_request(a, hops_min=5, hops_max=6):
    """The request: the song farthest across the sky that is still a handful of mixes away."""
    depth, todo = {a: 0}, [a]
    while todo:
        nxt = []
        for k in todo:
            for o in {j for i, j in G.edges if i == k} | {i for i, j in G.edges if j == k}:
                if o not in depth:
                    depth[o] = depth[k] + 1
                    nxt.append(o)
        todo = nxt
    pool = [k for k, d in depth.items() if hops_min <= d <= hops_max]
    return max(pool, key=lambda k: norm(sub(G.songs[k][0], G.songs[a][0])))


B = far_request(A)
PATH = G.path(A, B)
def neighbours(k):
    return {j for i, j in G.edges if i == k} | {i for i, j in G.edges if j == k}


NEXT = min(neighbours(B) - set(PATH), key=lambda k: norm(sub(G.songs[k][0], G.songs[B][0])))   # Up Next
AFTER = min(neighbours(NEXT) - set(PATH) - {NEXT}, key=lambda k: norm(sub(G.songs[k][0], G.songs[NEXT][0])))
P = lambda i: G.songs[i][0]  # noqa: E731


def scene(cam, routes=0.28, lit=(), gold_hops=(), dashed=(), stars_lit=(), gold_stars=(), ring=(), dust=True,
          clouds=1.0, songs=1.0, streak=None, lift=None, worn=None, big=()):
    """Everything drawn far to near. lit: lines drawn bright; gold_hops: (i, j) hops in gold; dashed: lines being
    looked for; stars_lit: stars blooming; gold_stars: the gold one (Now); ring: stars ringed (picked or asked
    for); streak: the camera's previous position, so near stars smear as it flies; lift: {song: height} to raise a
    set out of the disc; worn: {edge: weight} for lines worn in by mixing."""
    fr = Frame(cam)
    lift = lift or {}
    pos = lambda i: add(P(i), (0, 0, lift.get(i, 0)))  # noqa: E731
    items = []
    if clouds:
        for c, rad, col, op in G.clouds:
            q = cam.project(c)
            if q:
                # Near clouds wash the frame in their colour (the look Nick liked); only the very nearest go.
                items.append((q[2], "cloud", (c, rad, col, op * clouds)))
    if dust:
        for p, col, br in G.dust:
            q = cam.project(p)
            if q:
                items.append((q[2], "dust", (p, col, br)))
    for i, (p, col) in enumerate(G.songs):
        q = cam.project(pos(i))
        if q:
            items.append((q[2] - 0.01, "song", (i, col)))
    items.sort(key=lambda t: -t[0])
    lines_done = False
    for z, kind, data in items:
        if kind == "cloud":
            c, rad, col, op = data
            fr.soft(c, (rad, rad, rad * 0.32), col, op)
        elif kind == "dust":
            p, col, br = data
            q = cam.project(p)
            r = max(0.35, min(2.2, 0.022 * cam.focal / q[2]))
            o = min(1.0, br * (0.5 + 3.0 / q[2]))
            if streak is not None and q[2] < 3.2:
                prev = Cam(streak, add(streak, mul(cam.f, 10)), w=cam.w, h=cam.h, fov=2 * math.degrees(
                    math.atan(cam.h / 2 / cam.focal))).project(p)
                if prev:
                    fr.body.append(f'<line x1="{prev[0]:.1f}" y1="{prev[1]:.1f}" x2="{q[0]:.1f}" y2="{q[1]:.1f}" '
                                   f'stroke="{r2.mix(col, "#FFFFFF", 0.6)}" stroke-width="{r * 0.9:.1f}" '
                                   f'stroke-opacity="{o * 0.45:.2f}" stroke-linecap="round"/>')
                    continue
            fr.body.append(f'<circle cx="{q[0]:.1f}" cy="{q[1]:.1f}" r="{r:.2f}" '
                           f'fill="{r2.mix(col, "#FFFFFF", 0.55)}" fill-opacity="{o:.2f}"/>')
        elif kind == "song":
            if not lines_done and z < 1e9:
                pass
            i, col = data
            size, bright, glow = 0.05, 0.75 * songs, 5.0
            if i in stars_lit or i in ring:
                size, bright, glow = 0.075, 1.0, 7.0
            if i in big:
                size, glow = 0.11, 8.0
            colour = GOLD if i in gold_stars else r2.mix(col, "#FFFFFF", 0.15)
            fr.glow_dot(pos(i), size, colour, glow=glow, bright=bright)
    # Lines over the field (thin, they read on top; the depth they need comes from their ends).
    for i, j in G.edges:
        if (i, j) in lit or (j, i) in lit or (i, j) in gold_hops or (j, i) in gold_hops:
            continue
        if i in lift or j in lift:
            continue
        col = r2.mix(r2.mix(G.songs[i][1], G.songs[j][1], 0.5), "#FFFFFF", 0.25)
        w = 0.012
        op = routes
        if worn is not None:
            k = worn.get((i, j), 0)
            op, w = routes * (0.35 + 1.6 * k), w * (1 + 1.8 * k)
        if op > 0.01:
            fr.line(pos(i), pos(j), col, w, min(1.0, op), glow=0.5 if worn and worn.get((i, j), 0) > 0.6 else 0)
    for i in lift:
        fr.line(P(i), pos(i), "#CFE3FF", 0.008, 0.35, dash=True)
    for i, j in lit:
        fr.line(pos(i), pos(j), "#EAF4FF", 0.02, 0.9, glow=0.6)
    for i, j in dashed:
        fr.line(pos(i), pos(j), "#FFFFFF", 0.014, 0.75, dash=True)
    for i, j in gold_hops:
        fr.curve(hop_points(pos(i), pos(j)), GOLD, 0.03, 0.95)
    for i in ring:
        q = cam.project(pos(i))
        if q:
            fr.ring(pos(i), max(9, min(26, 0.32 * cam.focal / q[2])))
    for i in list(stars_lit) + list(gold_stars):
        fr.glow_dot(pos(i), 0.08 if i not in gold_stars else 0.1, GOLD if i in gold_stars else G.songs[i][1],
                    glow=7.0, bright=1.0)
    return fr


def hops(path):
    return [(path[k], path[k + 1]) for k in range(len(path) - 1)]


def along(path, t):
    """A point t of the way along the path's stars (0 to len-1)."""
    k = min(int(t), len(path) - 2)
    return lerp(P(path[k]), P(path[k + 1]), t - k)


# --- The shots ---------------------------------------------------------------------------------------------------

def plane_cam(at, toward, back=3.2, height=0.55, fov=50, ahead=6.0, **kw):
    d = unit(sub(toward, at))
    d = unit((d[0], d[1], 0))
    return Cam(add(sub(at, mul(d, back)), (0, 0, height)), add(add(at, mul(d, ahead)), (0, 0, -0.1)), fov=fov, **kw)


def shots(w, h):
    """Every still, by name, at w by h."""
    tall = h > w
    fov = 58 if tall else 40
    a, b = P(A), P(B)
    out = {}
    up = (0, 0, 1)
    L = norm(sub(b, a))
    d = unit((b[0] - a[0], b[1] - a[1], 0))
    side = unit(cross(d, up))
    m = lerp(a, b, 0.5)
    back = 1.25 if tall else 1.0

    def at(base, along=0.0, aside=0.0, high=0.0):
        return add(add(add(base, mul(d, along)), mul(side, aside)), mul(up, high))

    wide = Cam(mul((0, -15, 8), back), (0, 0, -1.4), fov=fov, w=w, h=h, roll=0.08)
    out["open"] = (scene(wide, routes=0.0, songs=0.7), dict(dim=0.4))
    mapped = Cam(mul((1.5, -13, 6.2), back), (0, 0, -1.0), fov=fov, w=w, h=h, roll=0.06)
    out["mapped"] = (scene(mapped, routes=0.42), {})
    mine = [e for e in G.edges if A in e]
    near_a = Cam(at(a, -1.0, -3.4 * back, 2.4 * back), at(a, 0.6), fov=fov, w=w, h=h)
    out["picked"] = (scene(near_a, routes=0.25, lit=mine, ring=[A], stars_lit=[j for e in mine for j in e]), {})
    tilt = Cam(at(a, -2.0 * back, 0.6, 0.95), at(lerp(a, b, 0.5), 0, 0, -0.35), fov=fov + 12, w=w, h=h, roll=-0.04)
    out["tilt"] = (scene(tilt, routes=0.3, lit=[e for e in mine if PATH[1] in e], ring=[A]), {})
    out["request"] = (scene(tilt, routes=0.3, ring=[A, B], big=[B], stars_lit=[B]), {})
    probes = []
    frontier = [A]
    for _ in range(3):
        nxt = []
        for s_ in frontier:
            for e in G.edges:
                if s_ in e:
                    o = e[1] if e[0] == s_ else e[0]
                    if norm(sub(P(o), b)) < norm(sub(P(s_), b)) + 0.4 and e not in probes:
                        probes.append(e)
                        nxt.append(o)
        frontier = nxt[:5]
    out["probing"] = (scene(tilt, routes=0.22, dashed=probes, ring=[A, B], big=[B], stars_lit=[B]), {})
    out["found"] = (scene(tilt, routes=0.2, dashed=hops(PATH), ring=[A, B], big=[B], stars_lit=[B]), {})
    hold = Cam(at(a, -1.3, -0.9, 0.7), at(a, 1.2, 0.2), fov=fov, w=w, h=h, roll=-0.05)
    out["hold"] = (scene(hold, routes=0.2, gold_stars=[A], big=[A]), dict(spot=(a, 0.42)))
    drop = Cam(at(m, -0.12 * L, 0.95 * L * back, 0.55 * L * back), at(m, 0, 0, 0.3), fov=fov + 4, w=w, h=h)
    out["drop"] = (scene(drop, routes=0.25, gold_hops=hops(PATH), stars_lit=PATH, gold_stars=[A]), {})
    for name, t, roll in (("flight1", 1.4, 0.1), ("flight2", 3.6, -0.08)):
        ahead = add(along(PATH, min(len(PATH) - 1.0, t + 1.8)), (0, 0, 0.1))
        tangent = unit(sub(along(PATH, min(len(PATH) - 1.0, t + 0.6)), along(PATH, t)))
        here = add(sub(along(PATH, t), mul(tangent, 1.7)), (0, 0, 1.15))
        cam = Cam(here, ahead, fov=fov + 18, w=w, h=h, roll=roll)
        out[name] = (scene(cam, routes=0.25, gold_hops=hops(PATH), stars_lit=PATH), {})
    arrive = Cam(at(b, 1.2, -1.9 * back, 1.2 * back), at(b, -0.6), fov=fov, w=w, h=h, roll=0.08)
    out["arrive"] = (scene(arrive, routes=0.2, gold_hops=hops(PATH)[-3:], stars_lit=PATH, gold_stars=[B], big=[B]), {})
    nx, af = P(NEXT), P(AFTER)
    def pair_cam(p, q, dist=2.3, high=0.8, roll=0.0):
        """A camera square on to the line from p to q, so p sits left and q right."""
        dd = unit((q[0] - p[0], q[1] - p[1], 0))
        sd = unit(cross(dd, up))
        mm = lerp(p, q, 0.5)
        span = norm(sub(q, p))
        return Cam(add(add(mm, mul(sd, dist * span * back)), mul(up, high * span * back)), add(mm, (0, 0, -0.05)),
                   fov=fov, w=w, h=h, roll=roll)
    booth = pair_cam(b, nx)
    out["booth-now"] = (scene(booth, routes=0.18, lit=[(B, NEXT)], gold_stars=[B], stars_lit=[NEXT], big=[B, NEXT]), {})
    booth2 = pair_cam(nx, af, roll=0.04)
    out["booth-mixed"] = (scene(booth2, routes=0.18, lit=[(NEXT, AFTER)], gold_stars=[NEXT], stars_lit=[AFTER],
                                big=[NEXT, AFTER]), {})
    rnd = random.Random(4)
    worn = {e: rnd.random() ** 3 for e in G.edges}
    for e in hops(PATH) + [(B, NEXT), (NEXT, AFTER)]:
        worn[(min(e), max(e))] = 1.0
    mid = Cam((-9, -15, 8.5) if not tall else (-10, -19, 11), (0.5, 0.5, -0.5), fov=fov, w=w, h=h, roll=-0.06)
    out["worn"] = (scene(mid, routes=0.55, worn=worn), {})
    chain = G.path(B, far_request(B, 4, 5))
    rise = {s: 1.6 + 0.15 * k for k, s in enumerate(chain)}
    centre = lerp(P(chain[0]), P(chain[-1]), 0.5)
    plan = Cam(add(centre, (-1.0, -7.5, 3.2)), add(centre, (0, 0, 1.2)), fov=fov, w=w, h=h)
    set_lines = hops(chain)
    out["plan"] = (scene(plan, routes=0.16, lit=set_lines, stars_lit=chain, lift=rise), {})
    plan2 = Cam(add(centre, (1.2, -4.6, 2.6)), add(centre, (0, 0, 1.7)), fov=fov, w=w, h=h, roll=0.05)
    out["plan-check"] = (scene(plan2, routes=0.12, gold_hops=set_lines, stars_lit=chain, lift=rise), {})
    orbit = Cam((16, -14, 7.5) if not tall else (20, -18, 10), (0, 0, -0.5), fov=fov, w=w, h=h, roll=0.1)
    out["orbit"] = (scene(orbit, routes=0.38, worn=worn), {})
    up = Cam(add(at(m, -0.3 * L, 0.6 * L, 0.9 * L), (0, 0, 2.0)), at(m, 0, 0, -0.5), fov=fov + 6, w=w, h=h, roll=0.04)
    out["pullup"] = (scene(up, routes=0.3, gold_hops=hops(PATH), stars_lit=PATH), {})
    top = Cam(mul((3, -15, 19), back), (0, 0, -1.2), fov=fov, w=w, h=h, roll=0.12)
    out["top"] = (scene(top, routes=0.32, gold_hops=hops(PATH), stars_lit=PATH), {})
    out["wordmark"] = (scene(top, routes=0.25, gold_hops=hops(PATH)), dict(dim=0.5))
    out["endcard"] = (scene(top, routes=0.12, songs=0.6), dict(dim=0.78))
    # The social cut's cold open: the gold Now pulsing mid-build, the request already lit, the probes reaching.
    out["cold"] = (scene(tilt, routes=0.22, dashed=probes, gold_stars=[A], ring=[B], big=[B, A], stars_lit=[B]), {})
    out["fill"] = (scene(Cam((6, -16, 9) if not tall else (7, -20, 12), lerp(nx, af, 0.5), fov=fov, w=w, h=h),
                         routes=0.3, gold_hops=hops(PATH) + [(B, NEXT), (NEXT, AFTER)],
                         stars_lit=PATH + [NEXT, AFTER], gold_stars=[AFTER]), {})
    return out


def badge():
    """Apple's badge as a PNG for board.swift, from the official artwork, unaltered (docs/marketing/store/badges)."""
    out = os.path.join(OUT, "badge-app-store-black.png")
    subprocess.run(["rsvg-convert", "-h", "400", "-o", out, BADGE], check=True)
    return out


def main(args):
    os.makedirs(OUT, exist_ok=True)
    print("path", PATH, "next", NEXT, AFTER)
    for tag, (w, h) in (("16x9", (960, 540)), ("9x16", (540, 960))):
        for name, (fr, opts) in shots(w, h).items():
            if args and name not in args:
                continue
            src = os.path.join(OUT, f"{name}-{tag}.svg")
            with open(src, "w") as f:
                f.write(fr.svg(**opts))
            subprocess.run(["rsvg-convert", "-o", src[:-4] + ".png", src], check=True)
            print("wrote", os.path.basename(src[:-4] + ".png"))
    print("wrote", badge())


if __name__ == "__main__":
    main(sys.argv[1:])
