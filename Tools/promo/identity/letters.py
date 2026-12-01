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


def hop_flight(end=(2750, 800), a_end=6, h=(0.4, 0.35), n=200):
    """Round 5: the comet's way. Nick on round 4's frames: the trail "originates inside the stalk of the h and jumps
    upwards at an awkward angle that doesn't track the r's arm whatsoever"; his red line runs up the arm, on through
    the top of the h and out over "op". So the way is A1's arm's own centreline (r_hop's), carried on past the h as
    one cubic that leaves at the arm's angle and eases out a little above the parabola's own course (which tops out at
    the cap height, an overline). The h hides it where it crosses. Returns the points and where the arm ends."""
    sp = SP
    xs, _ = layout("Starhop")
    xr = xs[3] + origin_offset("r")
    xh = xs[4] + origin_offset("h")
    arm = hop((xr + sp.V / 2, 250), (xh + 50, 600), n=n)
    p2, c = arm[-1], arm[-2]
    a = math.atan2(p2[1] - c[1], p2[0] - c[0])
    span = math.hypot(end[0] - p2[0], end[1] - p2[1])
    p1 = (p2[0] + math.cos(a) * span * h[0], p2[1] + math.sin(a) * span * h[0])
    q = (end[0] - math.cos(math.radians(a_end)) * span * h[1], end[1] - math.sin(math.radians(a_end)) * span * h[1])
    on = []
    for i in range(1, n + 1):
        t = i / n
        m = 1 - t
        on.append((m ** 3 * p2[0] + 3 * m * m * t * p1[0] + 3 * m * t * t * q[0] + t ** 3 * end[0],
                   m ** 3 * p2[1] + 3 * m * m * t * p1[1] + 3 * m * t * t * q[1] + t ** 3 * end[1]))
    return arm + on, len(arm) - 1


def comet_arm(neck=64, thin=(1700, 1900), fade_x=1780):
    """Round 5b. Nick on round 5: "narrow [the r's arm] as it approaches the star's trail, such that it looks like the
    star's trail is not separate from the R, but actually both coming from and a part of the R's arm", with the ink
    fading to the star's gold on the way, "such that the R itself is untouched". Then, on the first two tries (a taper
    to the arm's end, to an eighth and then to 38%): "The top of the R is pinching just slightly too much, which gives
    it a rounded curve that starts to face down, which in turn lends itself to the same improper path jumping off
    effect that we had with the trail earlier." A taper still closing at the h turns the arm's top edge down just as
    the trail, widening, turns its own up.

    So the arm is drawn on A1's own line with its edges square to the line (the way the trail is drawn), at the
    nib's own width (hypot(V ty, H tx)) off the stem; between x `thin[0]` and `thin[1]` it narrows, on a smoothstep
    that starts and ends level, to `neck`, and it holds that width on into the h. Its edges are parallel to the line
    where it goes behind the h, and the trail comes out at the same width, so both edges run straight on through.
    Returns the arm, the point the fade starts, the point it ends (where the arm meets the h's stem) and the neck."""
    sp = SP
    xs, _ = layout("Starhop")
    xr = xs[3] + origin_offset("r")
    xh = xs[4] + origin_offset("h")
    pts = hop((xr + sp.V / 2, 250), (xh + 50, 600), n=240)
    sm = lambda u: u * u * (3 - 2 * u)
    top, bot = [], []
    for i, p in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        tx, ty = (b[0] - a[0]) / d, (b[1] - a[1]) / d
        f = sm(max(0.0, min(1.0, (p[0] - thin[0]) / (thin[1] - thin[0]))))
        hw = (math.hypot(sp.V * ty, sp.H * tx) * (1 - f) + neck * f) / 2
        top.append((p[0] - ty * hw, p[1] + tx * hw))
        bot.append((p[0] + ty * hw, p[1] - tx * hw))
    arm = fix(poly(top + bot[::-1]))
    i = next(j for j, p in enumerate(pts) if p[0] >= xh)
    start = next(p for p in pts if p[0] >= fade_x)
    return arm, start, pts[i], float(neck)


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


# --- Round 3: A5, the shooting star -------------------------------------------------------------------------------

PERIOD_KERN = 0   # the full stop's own spacing after the p, by eye


def period_at():
    """Where the full stop sits after "Starhop" (its centre and radius, in the word's units), and the word's width
    with it."""
    xs, width = layout("Starhop")
    p = font_glyph(".")
    x = width + TRACK + PERIOD_KERN
    b = p.bounds
    cx, cy, r = x + (b[0] + b[2]) / 2, (b[1] + b[3]) / 2, (b[2] - b[0]) / 2
    return cx, cy, r, x + HMTX[CMAP[ord(".")]][0]


def r_trail(leave=250, end_gap=40, rise=640, taper=(0.1, 300)):
    """A5, the trail: the r's arm leaves the stem as A1's does but never lands, thinning to nothing short of the
    h, as the trail the star left."""
    sp = SP
    xs, _ = layout("Starhop")
    xr = xs[3] + origin_offset("r")
    xh = xs[4] + origin_offset("h")
    pts = hop((xr + sp.V / 2, leave), (xh - end_gap, rise))
    arm = stroke(pts, sp.V, sp.H, taper1=taper)
    base, width, _ = plain(swap={3: r4.stem(sp, 0, 0, sp.X)})
    return U(base, arm), arm


def ribbon(pts, v, h, f=lambda u: 1.0):
    """A long, gentle stroke as one outline: the face's nib width (hypot(v * ty, h * tx), thick moving vertically,
    thin moving across) laid square across the line at each point, times f(share of the length). The pen's swept
    union is exact but fails on a stroke this long."""
    from pen import resample
    q = resample(pts)
    L = [0.0]
    for a, b in zip(q, q[1:]):
        L.append(L[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    left, right = [], []
    for i, p in enumerate(q):
        a, b = q[max(i - 1, 0)], q[min(i + 1, len(q) - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1.0
        tx, ty = (b[0] - a[0]) / d, (b[1] - a[1]) / d
        w = math.hypot(v * ty, h * tx) / 2 * f(L[i] / L[-1])
        left.append((p[0] - ty * w, p[1] + tx * w))
        right.append((p[0] + ty * w, p[1] - tx * w))
    return fix(poly(left + right[::-1]))


def r_over(peak=960, leave=250, taper=None):
    """A5, over: one trail from the r's arm, over "hop", down to the full stop."""
    sp = SP
    xs, _ = layout("Starhop")
    xr = xs[3] + origin_offset("r")
    cx, cy, r, _ = period_at()
    p0 = (xr + sp.V / 2, leave)
    pts = cubic(p0, (xr + 120, peak + 160), (cx - 380, peak + 120), (cx - r * 0.3, cy + r * 0.6))
    arm = ribbon(pts, sp.V, sp.H, f=taper or (lambda u: 1.0))
    base, width, _ = plain(swap={3: r4.stem(sp, 0, 0, sp.X)})
    return U(base, arm), arm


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
    xs, width = layout("Starhop")
    cx, cy, r, wp = period_at()
    # A1's arm's centreline (the sign-off's star climbs it), as r_hop draws it.
    xr = xs[3] + origin_offset("r")
    xh = xs[4] + origin_offset("h")
    out["hop.line"] = {"pts": hop((xr + SP.V / 2, 250), (xh + 50, 600))}
    out["period"] = {"cx": cx, "cy": cy, "r": r, "width": wp}
    pts, arm_end = hop_flight()
    out["hop.flight"] = {"pts": [[round(x, 2), round(y, 2)] for x, y in pts], "arm_end": arm_end}
    arm, f0, f1, w = comet_arm()
    put("comet.arm", arm, width, xs)
    put("comet", U(base, arm), width, xs)
    out["comet.fade"] = {"from": list(f0), "to": list(f1), "w": w}
    word, arm = r_trail()
    put("trail", word, width, xs)
    put("trail.arm", arm, width, xs)
    word, arm = r_over()
    put("over", word, width, xs)
    put("over.arm", arm, width, xs)
    return out


def site_svg(dest, cap_px=12.0, fill="#E8ECF4"):
    """The wordmark's word for the site's header (docs/design/wordmark.md, round 5b), in the page's --ink-1: at 12px
    of cap height the comet is left off, so it's the word with A1's r, its arm narrowing into the h, all in ink. The
    box is centred on the cap height's middle, as the header centres the caps on the icon, and starts 10 units right
    of the origin, the face's side bearing, so the page's gap is the old lockup's (a quarter of the icon). Returns the
    size in CSS pixels at `cap_px` of cap height (a 32px icon beside it)."""
    _, base, _, _, _ = r_hop()
    word = U(base, comet_arm()[0])
    x0, y0, x1, y1 = word.bounds
    mid = full.FACE.C / 2
    half = max(y1 - mid, mid - y0) + 2
    left, right = min(10, math.floor(x0)), math.ceil(x1) + 2
    k = cap_px / full.FACE.C
    w, h = (right - left) * k, 2 * half * k
    with open(dest, "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{left} {-(mid + half):.0f} {right - left} {2 * half:.0f}" '
                f'width="{w:.1f}" height="{h:.1f}"><title>Starhop</title>'
                f'<path transform="scale(1 -1)" fill="{fill}" d="{svg_d(word)}"/></svg>\n')
    return w, h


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
        rows = [(k, v) for k, v in out.items() if (not only or k in only) and "." not in k and "d" in v]
        H = 1000
        body = []
        for i, (name, w) in enumerate(rows):
            dot = ""
            if "period" in out and name in ("hop", "trail", "over"):
                pd = out["period"]
                dot = f'<circle cx="{pd["cx"]:.0f}" cy="{pd["cy"]:.0f}" r="{pd["r"]:.0f}" fill="#F7B83D"/>'
            body.append(f'<g transform="translate(120 {H * i + 760}) scale(1 -1)"><path d="{w["d"]}" fill="#fff"/>{dot}</g>')
            body.append(f'<text x="40" y="{H * i + 120}" fill="#8a8fa8" font-size="60" font-family="Helvetica">{name}</text>')
        with open(dest, "w") as f:
            f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="4000" height="{H * len(rows)}" '
                    f'viewBox="0 0 4000 {H * len(rows)}"><rect width="100%" height="100%" fill="#060911"/>{"".join(body)}</svg>')
    print(", ".join(f"{k} {v['width']:.0f}" for k, v in out.items() if "width" in v))
    if "--site" in sys.argv:
        w, h = site_svg(sys.argv[sys.argv.index("--site") + 1])
        print(f"site word {w:.1f} x {h:.1f} px")
