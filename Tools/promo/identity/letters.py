#!/usr/bin/env python3
"""The wordmark's letters, round 2 (docs/design/wordmark.md). Nick on round 1's A: "A is fine, just a bit plain isn't
it". So the word keeps A's lockup and takes one detail drawn inside its own letters, by the face's own rules
(Tools/promo/face: r4.py's contours, F2's settings), never a stroke laid on top.

Each word is built here in font units, its letters placed as the face spaces them plus the wordmark's own spacing
(round 1's: 10 units tighter a pair, the h 24 in under the r's arm, the a 6 nearer the t), and written to
build/identity/r2/words.json as SVG path data for wordmarks.swift.

    build/fontenv/bin/python -I Tools/promo/identity/letters.py [--preview out.svg]
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "Tools", "promo", "face"))

import pathops
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont

import full
import r4
from geo import U, D, I, rect, poly, se, above, below, left_of, right_of, remap, fix, drop_specks, stroke
from pen import sarc, cubic, chain

SP = full.FACE
FONT = TTFont(os.path.join(ROOT, "Tools", "promo", "face", "fonts", "Starhop-Semibold.otf"))
GS = FONT.getGlyphSet()
CMAP = FONT.getBestCmap()
HMTX = FONT["hmtx"]
TRACK = -10
KERN = {"rh": -24, "ta": -6}


def shift(p, dx, dy=0.0):
    return remap(p, lambda a: (a[0] + dx, a[1] + dy))


def font_glyph(c):
    p = pathops.Path()
    GS[CMAP[ord(c)]].draw(p.getPen())
    return fix(p)


def built(c, sp=SP):
    return drop_specks(full.c_S(sp) if c == "S" else r4.glyph(sp, c))


def origin_offset(c):
    """How far the face's builder draws a letter from where the font has it."""
    return font_glyph(c).bounds[0] - built(c).bounds[0]


def layout(word):
    """Each letter's origin, in font units, with the wordmark's spacing."""
    xs, x = [], 0.0
    for i, c in enumerate(word):
        if i:
            x += HMTX[CMAP[ord(word[i - 1])]][0] + TRACK + KERN.get(word[i - 1] + c, 0)
        xs.append(x)
    width = x + HMTX[CMAP[ord(word[-1])]][0]
    return xs, width


def plain(word="Starhop", swap=None):
    """The word as the font draws it; `swap` maps a letter's index to a path drawn in builder units (placed like the
    builder's own letter) or to a path already in the word's units (key 'word')."""
    swap = swap or {}
    xs, width = layout(word)
    parts = []
    for i, c in enumerate(word):
        if i in swap:
            parts.append(shift(swap[i], xs[i] + origin_offset(c)))
        else:
            parts.append(shift(font_glyph(c), xs[i]))
    for p in swap.get("word", []):
        parts.append(p)
    return U(*parts), width, xs


def svg_d(p):
    pen = SVGPathPen(None, ntos=lambda v: ("%.1f" % v).rstrip("0").rstrip("."))
    p.draw(pen)
    return pen.getCommands()


# --- The details ------------------------------------------------------------------------------------------------

def hop(p0, p1, n=60, k=(0.15, 0.69)):
    """The icon's gold arc (One hop: M 11 40 Q 16 22 44 14) from p0 to p1: steep off p0, flattening into p1. k is
    the control point as a share of the run and the rise."""
    cx, cy = p0[0] + (p1[0] - p0[0]) * k[0], p0[1] + (p1[1] - p0[1]) * k[1]
    out = []
    for i in range(n + 1):
        t = i / n
        m = 1 - t
        out.append((m * m * p0[0] + 2 * m * t * cx + t * t * p1[0], m * m * p0[1] + 2 * m * t * cy + t * t * p1[1]))
    return out


def r_hop(leave=250, land=600, into=50, k=(0.15, 0.69), taper=(0.82, 140)):
    """A1. The r's arm is the hop: it leaves the r's stem and lands on the h, steep off the stem and flattening into
    the h as the icon's arc does, so Star hops to hop. The h's ascender runs on above where it lands. Returns the
    word, the word without the arm, and the arm alone (the sign-off draws the arm on)."""
    sp = SP
    xs, _ = layout("Starhop")
    xr = xs[3] + origin_offset("r")
    xh = xs[4] + origin_offset("h")
    pts = hop((xr + sp.V / 2, leave), (xh + into, land), k=k)
    arm = stroke(pts, sp.V, sp.H, taper1=taper)
    base, width, _ = plain(swap={3: r4.stem(sp, 0, 0, sp.X)})
    return U(base, arm), base, arm, width, xs


def t_bar(rise=110, drop=40, reach=30, k=(0.15, 0.69)):
    """A2. The t's crossbar on the hop's arc: it rises left to right, steep off its left end, flattening out past
    the stem, as the t's slanted top already does."""
    sp = SP
    t = built("t")
    x0, V, X = sp.bar_l, sp.V, sp.X
    hb = sp.H * 0.9
    t = D(t, D(rect(-5, X - hb - 1, x0 + V + sp.bar_r + 5, X + 1), rect(x0, -400, x0 + V, 900)))
    yc = X - hb / 2
    pts = hop((0, yc - drop), (x0 + V + sp.bar_r + reach, yc - drop + rise), k=k)
    return {1: U(t, stroke(pts, sp.V, sp.H, width=hb, cut0=90, cut1=90))}


def lean(h=True, p=True):
    """A3. The h's ascender and the p's foot cut on the t's slant (24 degrees, rising right): every free stem end in
    the word leans the way the hop goes."""
    sp = SP
    drop = sp.V * math.tan(math.radians(sp.slant))
    e = 5 * drop / sp.V
    out = {}
    if h:
        top = sp.ASC
        out[4] = D(built("h"), poly([(-5, top - drop - e), (sp.V + 5, top + e), (sp.V + 5, top + 50), (-5, top + 50)]))
    if p:
        bot = sp.DESC
        out[6] = D(built("p"), poly([(-5, bot - 50), (sp.V + 5, bot - 50), (sp.V + 5, bot + drop + e), (-5, bot - e)]))
    return out


def export():
    out = {}
    def put(name, p, width, xs):
        out[name] = {"d": svg_d(p), "width": width, "origins": xs}
    put("plain", *plain())
    word, base, arm, width, xs = r_hop()
    put("hop", word, width, xs)
    put("hop.base", base, width, xs)
    put("hop.arm", arm, width, xs)
    put("bar", *plain(swap=t_bar()))
    put("lean", *plain(swap=lean()))
    return out


# Tried and not shown (preview with --tried): the t's top drawn on the hop (convex it reads as a bump; concave, a
# thorn; overhanging, a pennant); the r's arm running over its shoulder into the h (a lump where it turns up); the
# h's top hooked like the f (it reads as "fn"); the h's shoulder springing low as the hop (it lost the h).
def tried():
    out = {}
    def put(name, p, width, xs):
        out[name] = {"d": svg_d(p), "width": width, "origins": xs}
    for name, fn in [("hop high", lambda: (lambda r: (r[0], r[3], r[4]))(r_hop(leave=260, land=650))),
                     ("bar low", lambda: plain(swap=t_bar(rise=70, drop=34, reach=24))),
                     ("bar steep", lambda: plain(swap=t_bar(rise=140, drop=64, reach=40))),
                     ("bar long", lambda: plain(swap=t_bar(rise=90, drop=40, reach=60))),
                     ("lean h only", lambda: plain(swap=lean(p=False)))]:
        r = fn()
        put(name, *r)
    return out


if __name__ == "__main__":
    out = export()
    os.makedirs(os.path.join(ROOT, "build", "identity", "r2"), exist_ok=True)
    with open(os.path.join(ROOT, "build", "identity", "r2", "words.json"), "w") as f:
        json.dump(out, f)
    if "--preview" in sys.argv:
        if "--tried" in sys.argv:
            out.update(tried())
        dest = sys.argv[sys.argv.index("--preview") + 1]
        only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else None
        rows = [(k, v) for k, v in out.items() if (not only or k in only) and "." not in k]
        H = 1000
        body = []
        for i, (name, w) in enumerate(rows):
            body.append(f'<g transform="translate(120 {H * i + 760}) scale(1 -1)"><path d="{w["d"]}" fill="#fff"/></g>')
            body.append(f'<text x="40" y="{H * i + 120}" fill="#8a8fa8" font-size="60" font-family="Helvetica">{name}</text>')
        with open(dest, "w") as f:
            f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="4000" height="{H * len(rows)}" '
                    f'viewBox="0 0 4000 {H * len(rows)}"><rect width="100%" height="100%" fill="#060911"/>{"".join(body)}</svg>')
    print(", ".join(f"{k} {v['width']:.0f}" for k, v in out.items()))
