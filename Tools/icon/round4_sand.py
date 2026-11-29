#!/usr/bin/env python3
"""Icon round 4 (2026-11-29): the sound figure on its own, asymmetric, with a light hint of what Starhop does.

    python3 -I Tools/icon/round4_sand.py [key ...]     # concept sketches into build/icon/round4/
    python3 -I Tools/icon/round4_sand.py board         # the board Nick sees, docs/design/icon-round4/concepts.png
    python3 -I Tools/icon/round4_sand.py probe KEY     # the sketch with its crossings numbered, for choosing a hop

Nick on round 3's takes (The Fifth, sounded): he liked round 3's set-aside Sound figure on its own more than the
knot, "perhaps the icon could actually be asymmetric", and it "needs to communicate purpose just a bit better
maybe? Nothing intense".

Chladni (Entdeckungen über die Theorie des Klanges, 1787): sand strewn on a plate that is bowed to sound runs off
the parts that shake and gathers on the lines that stay still. Where two lines cross, it heaps. Read that way a
sand figure is already a star map: heaps of light joined by the lines the sand found. That is the hint of
purpose, and it costs nothing: the figure stays a figure.

A square plate's figures are symmetric (a mode and its mirror sound together), which is how round 3's Chladni
sketches turned into crosses and bursts. Here the pair is unequal (the plate bowed off-centre does that), and the
tile is a turned window onto a larger plate, so no axis of the figure lines up with the tile.

Sketches show the idea and the shape; material (glass, light, the nebula) is decided after Nick picks.
"""
import math
import os
import random
import subprocess
import sys
from collections import deque

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import round2 as r2  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "build", "icon", "round4")
DOCS = os.path.join(ROOT, "docs", "design", "icon-round4")
S = 1024
NIGHT = r2.NIGHT
PI = math.pi


def walk(stops, f):
    """A colour f of the way along a list of stops."""
    k = max(0.0, min(1.0, f)) * (len(stops) - 1)
    i = min(int(k), len(stops) - 2)
    return r2.mix(stops[i], stops[i + 1], k - i)


# The plate --------------------------------------------------------------------------------------------------

class Plate:
    """A sounding square plate seen through a turned window. modes: [(weight, m, n)], each cos(m pi x) cos(n pi y)
    on the unit plate. win: (cx, cy, size, angle), the window's centre, side and turn in plate units."""

    def __init__(self, modes, win):
        self.modes, (self.cx, self.cy, self.size, th) = modes, win
        self.c, self.s = math.cos(th), math.sin(th)

    def at(self, X, Y):
        """The plate's displacement at tile pixel (X, Y), and its gradient per pixel."""
        a, b = (X / S - 0.5) * self.size, (Y / S - 0.5) * self.size
        x, y = self.cx + a * self.c - b * self.s, self.cy + a * self.s + b * self.c
        u = gx = gy = 0.0
        for w, m, n in self.modes:
            cx, sx = math.cos(m * PI * x), math.sin(m * PI * x)
            cy, sy = math.cos(n * PI * y), math.sin(n * PI * y)
            u += w * cx * cy
            gx -= w * m * PI * sx * cy
            gy -= w * n * PI * cx * sy
        k = self.size / S
        return u, (gx * self.c + gy * self.s) * k, (-gx * self.s + gy * self.c) * k


class Blend:
    """One figure turning into another across the tile: the mix. s(X, Y) runs 0 to 1."""

    def __init__(self, a, b, s):
        self.a, self.b, self.f = a, b, s

    def at(self, X, Y):
        ua, gxa, gya = self.a.at(X, Y)
        ub, gxb, gyb = self.b.at(X, Y)
        t = self.f(X, Y)
        # Normalise each by its typical gradient so neither figure's lines drown the other's.
        return ((1 - t) * ua / self.a.scale + t * ub / self.b.scale,
                (1 - t) * gxa / self.a.scale + t * gxb / self.b.scale,
                (1 - t) * gya / self.a.scale + t * gyb / self.b.scale)


def typical_gradient(plate, n=40):
    g = sorted(math.hypot(*plate.at(S * (i + 0.5) / n, S * (j + 0.5) / n)[1:]) for i in range(n) for j in range(n))
    return g[len(g) // 2]


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


# The figure as a grid: where the lines are, where they cross, and a route along them ----------------------------

G = 256  # grid cells across the tile


def grid(plate):
    cell = S / G
    u, g = [[0.0] * G for _ in range(G)], [[0.0] * G for _ in range(G)]
    for j in range(G):
        for i in range(G):
            v, gx, gy = plate.at((i + 0.5) * cell, (j + 0.5) * cell)
            u[j][i], g[j][i] = v, math.hypot(gx, gy)
    return u, g


def crossings(plate, u=None, g=None):
    """Where the sand heaps: points on a line where the plate's slope nearly vanishes (lines cross, or nearly)."""
    if u is None:
        u, g = grid(plate)
    cell = S / G
    med = sorted(v for row in g for v in row)[G * G // 2]
    found = []
    for j in range(3, G - 3):
        for i in range(3, G - 3):
            # Near a line (|u| over the typical slope is a distance in pixels) and nearly flat.
            if abs(u[j][i]) / med > 14 or g[j][i] / med > 0.35:
                continue
            if all(g[j + dj][i + di] >= g[j][i] for dj in range(-3, 4) for di in range(-3, 4)):
                found.append((g[j][i] / med, ((i + 0.5) * cell, (j + 0.5) * cell)))
    merged = []
    for _, p in sorted(found):
        if all(math.dist(p, q) > 60 for q in merged):
            merged.append(p)
    return merged


def route(plate, a, b, u=None, g=None):
    """The shortest run along the sand from crossing a to crossing b, as tile points."""
    if u is None:
        u, g = grid(plate)
    cell = S / G
    floor = typical_gradient(plate) / 2.4  # as the sand piles (sand(heap=2.4)), so the run crosses the heaps
    on = [[abs(u[j][i]) / max(g[j][i], floor) < 2.2 * cell or math.dist(((i + .5) * cell, (j + .5) * cell), a) < 56
           or math.dist(((i + .5) * cell, (j + .5) * cell), b) < 56 for i in range(G)] for j in range(G)]
    start, goal = (int(a[0] / cell), int(a[1] / cell)), (int(b[0] / cell), int(b[1] / cell))
    prev, q = {start: None}, deque([start])
    while q:
        c = q.popleft()
        if c == goal:
            break
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                n = (c[0] + di, c[1] + dj)
                if n not in prev and 0 <= n[0] < G and 0 <= n[1] < G and on[n[1]][n[0]]:
                    prev[n] = c
                    q.append(n)
    if goal not in prev:
        raise SystemExit(f"no sand runs from {a} to {b}")
    path, c = [], goal
    while c is not None:
        path.append(((c[0] + 0.5) * cell, (c[1] + 0.5) * cell))
        c = prev[c]
    return path[::-1]


# Sand -------------------------------------------------------------------------------------------------------

def sand(plate, colour_at, width=11.0, heap=2.4, grains=900000, dust=0.0035, seed=7, gold=None, part=None):
    """Grains strewn on the plate, kept where it's still. width: the line's half-width in pixels; heap: how much
    wider the sand piles where lines cross. gold: (points, radius), grains near that run are gold. part: "gold" or
    "plain" keeps only those grains (the icon's layers), with the same strewing."""
    rnd = random.Random(seed)
    floor = None
    out = []
    for _ in range(grains):
        X, Y = rnd.random() * S, rnd.random() * S
        u, gx, gy = plate.at(X, Y)
        gm = math.hypot(gx, gy)
        if floor is None:
            floor = typical_gradient(plate) / heap
        d = abs(u) / max(gm, floor)
        p = math.exp(-(d / width) ** 2)
        if rnd.random() > p and rnd.random() > dust:
            continue
        pile = min(1.0, floor / max(gm, 1e-9))  # 1 in a heap, small on a plain line
        colour = colour_at(X, Y)
        golden = bool(gold) and min(math.dist((X, Y), q) for q in gold[0][::3]) < gold[1]
        if golden:
            colour = r2.GOLD
        colour = r2.mix(colour, "#FFFFFF", rnd.random() * 0.25 + 0.3 * pile * pile)
        r = 1.5 + rnd.random() * 0.9
        if part and (part == "gold") != golden:
            continue
        out.append(f'<circle cx="{X:.1f}" cy="{Y:.1f}" r="{r:.2f}" fill="{colour}" '
                   f'fill-opacity="{0.55 + 0.45 * p:.2f}"/>')
    return "".join(out)


def glow(points, colour_at, r=46, opacity=0.55, gold_at=None):
    """The Star Map's round star under each heap: a soft round light, never spiked."""
    defs, body = "", ""
    for k, (x, y) in enumerate(points):
        c = r2.GOLD if gold_at is not None and k == gold_at else colour_at(x, y)
        defs += (f'<radialGradient id="g{k}"><stop offset="0" stop-color="#FFFFFF" stop-opacity="{opacity}"/>'
                 f'<stop offset="0.3" stop-color="{c}" stop-opacity="{opacity * 0.7:.2f}"/>'
                 f'<stop offset="1" stop-color="{c}" stop-opacity="0"/></radialGradient>')
        body += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="url(#g{k})"/>'
    return defs, body


def plate_ground():
    return f'<rect width="{S}" height="{S}" fill="{r2.mix(NIGHT, r2.KEY_DEEP[10], 0.22)}"/>'


def sketch(body, defs=""):
    return r2.svg(body, defs)


# The concepts -----------------------------------------------------------------------------------------------

COOL = [r2.KEY_A[9], r2.KEY_A[10], r2.KEY_A[11], r2.KEY_A[12], r2.KEY_A[1]]


def rising(X, Y):
    """0 at the lower left, 1 at the upper right."""
    return (X + (S - Y)) / (2 * S)


def by_rise(stops):
    return lambda X, Y: walk(stops, rising(X, Y))


FIGURES = {
    # name: (modes, window). Unequal pairs (eps) break the mirror; the turned window breaks the tile's axes.
    "a": ([(1, 4, 1), (-0.88, 1, 4), (0.45, 7, 2), (-0.45, 2, 7)], (0.49, 0.45, 0.57, -0.3)),
    "b": ([(1, 5, 2), (-0.9, 2, 5), (-0.52, 3, 1), (0.52, 1, 3)], (0.57, 0.42, 0.71, 0.13)),
    "c": ([(1, 5, 1), (-0.9, 1, 5), (0.54, 6, 2), (-0.54, 2, 6)], (0.47, 0.59, 0.54, -0.35)),
    "d": ([(1, 3, 1), (-0.88, 1, 3), (-0.74, 5, 2), (0.74, 2, 5)], (0.35, 0.67, 0.76, 0.03)),
    "e": ([(1, 4, 2), (-0.85, 2, 4), (0.57, 6, 3), (-0.57, 3, 6)], (0.35, 0.42, 0.62, 0.36)),
    "f": ([(1, 3, 1), (-0.9, 1, 3), (-0.74, 5, 2), (0.74, 2, 5)], (0.35, 0.67, 0.76, 0.03)),
    "g": ([(1, 7, 2), (-0.92, 2, 7), (0.9, 6, 3), (-0.9, 3, 6)], (0.64, 0.5, 0.63, 0.52)),
    "h": ([(1, 6, 2), (-0.75, 2, 6), (0.79, 5, 3), (-0.79, 3, 5)], (0.52, 0.55, 0.71, -0.05)),
    "i": ([(1, 4, 2), (-0.85, 2, 4), (0.57, 6, 3), (-0.57, 3, 6)], (0.35, 0.42, 0.62, 0.36)),
    "b13": ([(1, 5, 2), (-0.9, 2, 5), (-0.52, 3, 1), (0.52, 1, 3)], (0.55, 0.45, 0.95, 0.4)),
    "b16": ([(1, 5, 2), (-0.9, 2, 5), (-0.52, 3, 1), (0.52, 1, 3)], (0.5, 0.5, 1.0, -0.45)),
    "b1": ([(1, 5, 2), (-0.88, 2, 5), (-0.52, 3, 1), (0.52, 1, 3)], (0.5, 0.5, 1.0, 0.0)),
}


def figure(name):
    modes, win = FIGURES[name]
    return Plate(modes, win)


def probe(name, plate):
    """The figure with its crossings numbered, to choose where the hop runs."""
    pts = crossings(plate)
    body = plate_ground() + sand(plate, by_rise(COOL), grains=300000, heap=1.6)
    for k, (x, y) in enumerate(pts):
        body += (f'<circle cx="{x:.0f}" cy="{y:.0f}" r="16" fill="none" stroke="#FF3B30" stroke-width="3"/>'
                 f'<text x="{x + 20:.0f}" y="{y - 14:.0f}" font-family="Helvetica Neue" font-size="34" '
                 f'font-weight="700" fill="#FF3B30">{k}</text>')
    print(name, [(round(x), round(y)) for x, y in pts])
    return sketch(body)


def framed(name, src, dst, zoom=1.0, turn=0.0):
    """Figure `name` with its window moved so the tile point src (in its own framing) lands at dst, the window
    zoom times as wide and turned a further `turn` radians."""
    modes, (cx, cy, size, th) = FIGURES[name]
    a, b = (src[0] / S - 0.5) * size, (src[1] / S - 0.5) * size
    px, py = cx + a * math.cos(th) - b * math.sin(th), cy + a * math.sin(th) + b * math.cos(th)
    size, th = size * zoom, th + turn
    a, b = (dst[0] / S - 0.5) * size, (dst[1] / S - 0.5) * size
    return Plate(modes, (px - (a * math.cos(th) - b * math.sin(th)), py - (a * math.sin(th) + b * math.cos(th)),
                         size, th))


def light(points, colours, r=84, opacity=0.42):
    """A soft round light over each heap, in its colour (the Star Map's round star). Never spiked."""
    defs, body = "", ""
    for k, ((x, y), c) in enumerate(zip(points, colours)):
        core = r2.mix(c, "#FFFFFF", 0.35)
        defs += (f'<radialGradient id="l{k}"><stop offset="0" stop-color="{core}" stop-opacity="{opacity}"/>'
                 f'<stop offset="0.35" stop-color="{c}" stop-opacity="{opacity * 0.45:.2f}"/>'
                 f'<stop offset="1" stop-color="{c}" stop-opacity="0"/></radialGradient>')
        body += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="url(#l{k})"/>'
    return defs, body


def concept(plate, hops=(), now=None, lit=(), stars=False, heap=1.4):
    """The plate's sand in the key colours. hops: pairs of crossing indices whose runs are gold; now: the crossing
    whose heap is gold (the song that's playing); lit: the crossings that get a soft light. stars: draw the heaps
    as the Star Map's stars (white-hot cores), the hop with its glow, and some of the dust as stars."""
    u, g = grid(plate)
    pts = crossings(plate, u, g)
    colour = by_rise(COOL)
    run = []
    for a, b in hops:
        run += route(plate, pts[a], pts[b], u, g)
    if now is not None:
        run += [pts[now]] * 3
    tint = [r2.GOLD if k == now else colour(*pts[k]) for k in lit]
    defs, lights = light([pts[k] for k in lit], tint)
    body = plate_ground() + sand(plate, colour, heap=heap, gold=(run, 24) if run else None) + lights
    if stars:
        rnd = random.Random(11)
        defs += '<filter id="bloom" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="16"/></filter>'
        for a, b in hops:
            line = route(plate, pts[a], pts[b], u, g)
            d = "M" + " L".join(f"{x:.0f},{y:.0f}" for x, y in line[::2])
            body += (f'<path d="{d}" fill="none" stroke="{r2.GOLD}" stroke-width="34" stroke-linecap="round" '
                     f'stroke-opacity="0.5" filter="url(#bloom)"/>')
        for k, ((x, y), c) in enumerate(zip([pts[k] for k in lit], tint)):
            defs += (f'<radialGradient id="s{k}"><stop offset="0" stop-color="#FFFFFF"/>'
                     f'<stop offset="0.4" stop-color="{r2.mix(c, "#FFFFFF", 0.5)}" stop-opacity="0.9"/>'
                     f'<stop offset="1" stop-color="{c}" stop-opacity="0"/></radialGradient>')
            body += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="30" fill="url(#s{k})"/>'
        for _ in range(26):
            x, y = rnd.random() * S, rnd.random() * S
            body += (f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{2.2 + rnd.random() * 2.2:.1f}" '
                     f'fill="{r2.mix(colour(x, y), "#FFFFFF", 0.6)}" fill-opacity="0.85"/>')
    return sketch(body, defs), pts


# Three ways to say what it's for, on one figure, from least to most.
#   1. Alone: the figure and nothing else. Sound made visible, in the key colours.
#   2. One hop: one run of sand between two heaps is gold, rising to the gold heap (the song that's playing).
#      The Star Map's hop, found by the sand.
#   3. Star map: the heaps drawn as the map's stars, the hop glowing, some of the dust lit as stars.

FIGURE = lambda: framed("b", (222, 470), (180, 640), zoom=0.8, turn=0.3)  # noqa: E731
HOP, NOW = (2, 0), 0

PLATES = {
    "main": FIGURE,
    "alt-loop": lambda: framed("b", (222, 470), (200, 610), zoom=0.85, turn=0.18),
    "alt-wide": lambda: framed("b", (222, 470), (300, 600), zoom=1.1, turn=0.1),
    "alt-lattice": lambda: framed("c", (622, 370), (520, 540), zoom=1.12),
    "alt-turned": lambda: figure("b16"),
}

CONCEPTS = {
    "alone": lambda: concept(FIGURE())[0],
    "one-hop": lambda: concept(FIGURE(), hops=[HOP], now=NOW, lit=[HOP[0], NOW])[0],
    "star-map": lambda: concept(FIGURE(), hops=[HOP], now=NOW, lit=[HOP[0], NOW, 1], stars=True)[0],
    "alt-loop": lambda: concept(PLATES["alt-loop"]())[0],
    "alt-wide": lambda: concept(PLATES["alt-wide"]())[0],
    "alt-lattice": lambda: concept(PLATES["alt-lattice"]())[0],
    "alt-turned": lambda: concept(PLATES["alt-turned"]())[0],
}


# The board Nick sees ------------------------------------------------------------------------------------------

HEADER = ("Icon round 4: the sand figure",
          ["You liked the sand figure on its own. Here it is asymmetric: the plate is bowed off-centre, so a figure "
           "and its mirror no longer sound equally, and the tile is a turned window onto a larger plate. No axis of "
           "the figure lines up with the icon.",
           "Chladni (Entdeckungen über die Theorie des Klanges, 1787): sand on a sounding plate runs off the parts "
           "that shake and gathers on the lines that stay still, and where lines cross it heaps. So a sand figure is "
           "already a star map: heaps joined by the lines the sand found. That's the hint of purpose.",
           "Three ways to say what it's for, on one figure, from least to most. These are sketches of the idea; the "
           "material comes after you pick."])
CARDS = [
    ("alone", "1. Alone",
     "The figure and nothing else: sound made visible, in the key colours.",
     [("Says", "Music. Not yet what Starhop does."),
      ("At 29pt", "Blue lines on the night. Nothing to find.")]),
    ("one-hop", "2. One hop",
     "One run of sand between two heaps turns gold, rising to the song that's playing.",
     [("Says", "The Star Map's hop, found by the sand: the same gold hop as in the app and the trailer."),
      ("At 29pt", "The gold arc is the first thing you see."),
      ("Material, once picked", "The plate takes the nebula, the gold hop is the Liquid Glass layer, and the "
                                "heaps' light sits on top.")]),
    ("star-map", "3. Star map",
     "The heaps drawn as the map's stars, the hop glowing, some of the dust lit as stars.",
     [("Says", "The app, nearly word for word."),
      ("Watch", "It starts to tell rather than show, and the glow is the kind that reads as generated.")]),
]
ALSO = [
    (os.path.join(OUT, "round3-chladni.png"), "What you saw", "Round 3's sketch. Mirrored across its diagonal."),
    (os.path.join(OUT, "alt-loop.png"), "Closer", "The same figure with its whole loop in the tile."),
    (os.path.join(OUT, "alt-lattice.png"), "A lattice", "Another figure. Reads as a road map."),
]
PICK = ("My pick: 2. One gold stroke says Starhop, it's the hop people will see in the app and the trailer, and "
        "the figure stays a figure. 1 is the purest; 3 tells more than it needs to.")


def board():
    import round3_concepts as r3
    import shutil
    # rsvg reads images only from the board's own folder or below, so round 3's sketch is copied in.
    shutil.copy(os.path.join(ROOT, "build", "icon", "round3", "chladni.png"), os.path.join(OUT, "round3-chladni.png"))
    m, cw, gap, big = 90, 760, 64, 600
    width = 2 * m + 3 * cw + 2 * gap
    font = r3.FONT
    defs, body = "", ""
    body += (f'<text x="{m}" y="{m + 52}" font-family="{font}" font-size="60" font-weight="700" fill="#FFFFFF">'
             f'{r3.esc(HEADER[0])}</text>')
    y = m + 112
    for para in HEADER[1]:
        b, y = r3.text_block(m, y, para, 30, "#B4BAC6", 150)
        body += b
        y += 8
    top = y + 40
    bottoms = []
    for i, (key, title, what, notes) in enumerate(CARDS):
        x = m + i * (cw + gap)
        png = os.path.join(OUT, f"{key}.png")
        d, b = r3.squircle_image(png, x, top, big, f"b{i}")
        defs += d
        body += b
        mx = x + big + 30
        for j, sz in enumerate((128, 58)):
            d, b = r3.squircle_image(png, mx, top + big - (128 + 30 + 58) + j * (128 + 30), sz, f"m{i}{j}")
            defs += d
            body += b
        body += (f'<text x="{mx}" y="{top + big + 34}" font-family="{font}" font-size="21" fill="#7D8494">'
                 f'64 and 29pt</text>')
        yy = top + big + 92
        body += (f'<text x="{x}" y="{yy}" font-family="{font}" font-size="44" font-weight="700" fill="#FFFFFF">'
                 f'{r3.esc(title)}</text>')
        b, yy = r3.text_block(x, yy + 50, what, 28, "#F6BE45", 50)
        body += b
        yy += 14
        for label, note in notes:
            body += (f'<text x="{x}" y="{yy:.0f}" font-family="{font}" font-size="22" font-weight="700" '
                     f'letter-spacing="1.5" fill="#7D8494">{r3.esc(label.upper())}</text>')
            b, yy = r3.text_block(x, yy + 36, note, 28, "#E4E7EE", 50)
            body += b
            yy += 16
        bottoms.append(yy)
    y = max(bottoms) + 30
    body += f'<rect x="{m}" y="{y}" width="{width - 2 * m}" height="2" fill="#2A2F3A"/>'
    y += 70
    body += (f'<text x="{m}" y="{y}" font-family="{font}" font-size="34" font-weight="700" fill="#FFFFFF">'
             f'Also: the figure itself</text>')
    y += 40
    small, colw = 200, (width - 2 * m) // len(ALSO)
    for i, (png, title, why) in enumerate(ALSO):
        x = m + i * colw
        d, b = r3.squircle_image(png, x, y, small, f"a{i}")
        defs += d
        body += b
        body += (f'<text x="{x + small + 28}" y="{y + 40}" font-family="{font}" font-size="30" font-weight="700" '
                 f'fill="#FFFFFF">{r3.esc(title)}</text>')
        b, _ = r3.text_block(x + small + 28, y + 84, why, 26, "#B4BAC6", 30)
        body += b
    y += small + 90
    b, y = r3.text_block(m, y, PICK, 32, "#FFFFFF", 140, weight=600)
    body += b
    height = int(y + m - 30)
    body = f'<rect width="{width}" height="{height}" fill="#0E1015"/>' + body
    os.makedirs(DOCS, exist_ok=True)
    src = os.path.join(OUT, "board.svg")
    with open(src, "w") as f:
        f.write(f'<svg {r2.NS} width="{width}" height="{height}" viewBox="0 0 {width} {height}"><defs>{defs}</defs>'
                f'{body}</svg>')
    out = os.path.join(DOCS, "concepts.png")
    subprocess.run(["rsvg-convert", "-o", out, src], check=True)
    return out


def main(args):
    os.makedirs(OUT, exist_ok=True)
    if args == ["board"]:
        print("wrote", board())
        return
    if args and args[0] == "probe":
        for name in args[1:] or FIGURES:
            plate = PLATES[name]() if name in PLATES else figure(name)
            r2.render(probe(name, plate), os.path.join(OUT, f"probe-{name}.png"), 1024)
        return
    for key in args or CONCEPTS:
        r2.render(CONCEPTS[key](), os.path.join(OUT, f"{key}.png"), 1024)
        print("wrote", key)


if __name__ == "__main__":
    main(sys.argv[1:])
