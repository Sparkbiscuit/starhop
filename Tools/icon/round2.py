#!/usr/bin/env python3
"""Icon round 2 (2026-11-29): six directions, each from one real reference, drawn as thumbnails.

    python3 -I Tools/icon/round2.py [key ...]

Nick on round 1: the Rose Window reads as a church, and the two star alternatives were "low effort ai slop"
(glowing orbs on an arc over cloud noise). What he valued was the first round's research: real crafts with a
source, spun for Starhop. So every direction here starts from a credited reference (docs/design/icon.md,
"Round 2"), keeps to geometry and print (code is honest at those, dishonest at imitating a hand), has no
radial symmetry, halo, glow or eight-pointed star, and fills its tile.

Writes build/icon/round2/<key>.png (1024) and build/icon/round2/thumbs.png. Needs rsvg-convert.
"""
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "build", "icon", "round2")
S = 1024
NS = 'xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"'

# Starhop's own colours: the key palette (StarhopCore KeyPaletteTable, dark A and B, light-mode A), the night and
# the star gold.
KEY_A = {1: "#0BC7A6", 2: "#68C36D", 3: "#A8B532", 4: "#D6A20A", 5: "#F28E42", 6: "#FB817A", 7: "#F37FB0",
         8: "#DA87DE", 9: "#B296FF", 10: "#81A8FF", 11: "#22B8FB", 12: "#0DC1D0"}
KEY_B = {1: "#71E6C9", 2: "#9DE29F", 3: "#CBD77D", 4: "#F0C871", 5: "#FEBE92", 6: "#FFBAB3", 7: "#FFB5D1",
         8: "#F4B4F7", 9: "#D1C4FE", 10: "#B6CEFF", 11: "#95D7FF", 12: "#61E3F1"}
KEY_DEEP = {1: "#026755", 2: "#0A6B1D", 3: "#575E02", 4: "#705302", 5: "#874300", 6: "#972E2D", 7: "#902E5C",
            8: "#7D3682", 9: "#5F439C", 10: "#3152A5", 11: "#015F86", 12: "#02646D"}
NIGHT = "#0A0D16"
GOLD, GOLD_DEEP, GOLD_LIGHT = "#F6BE45", "#C47A10", "#FFF0BE"


def mix(a, b, t):
    """sRGB hex a toward b by t."""
    pa = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    pb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02X}" for x, y in zip(pa, pb))


def svg(body, defs="", size=S):
    return f'<svg {NS} width="{size}" height="{size}" viewBox="0 0 {S} {S}"><defs>{defs}</defs>{body}</svg>'


def render(text, out, size=S):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    src = out[:-4] + ".svg"
    with open(src, "w") as f:
        f.write(text)
    subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", out, src], check=True)


def poly(points, fill, extra=""):
    d = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
    return f'<polygon points="{d}" fill="{fill}" {extra}/>'


# 1. Interaction of Keys: Josef Albers, Homage to the Square (1950-76) --------------------------------------
# Albers nests three or four squares and sets each lower than centre: the margins below, beside and above a
# square run 1:2:3, so the squares sink. Ours rise and step right, a hop, and the colours are harmonic
# neighbours on the key wheel, so each square changes the one it sits in, as Albers' colours do.

def albers():
    unit = S / 10
    colours = [mix(NIGHT, KEY_DEEP[9], 0.55), KEY_DEEP[9], KEY_A[10], GOLD]
    body = f'<rect width="{S}" height="{S}" fill="{colours[0]}"/>'
    for i, c in enumerate(colours[1:], start=1):
        side = S - 2 * i * unit
        # Each step: 0.5 unit above, 1.5 below (Albers' 1:3, upside down), 0.75 right, 1.25 left.
        x = i * 1.25 * unit
        y = i * 0.5 * unit
        body += f'<rect x="{x:.1f}" y="{y:.1f}" width="{side:.1f}" height="{side:.1f}" fill="{c}"/>'
    return svg(body)


# 2. Tonnetz: Leonhard Euler, Tentamen novae theoriae musicae (1739) ---------------------------------------
# Harmony as a lattice of triangles: each triangle a chord, and a smooth move is a flip to the neighbour that
# shares an edge. Ours: a run of triangles in walking key colours across the lattice, to the gold.

def tonnetz():
    s = S / 3.3
    h = s * math.sqrt(3) / 2

    def P(j, r):
        return (j * s + r * s / 2, r * h)

    def up(j, r):      # apex up: P(j, r) over P(j-1, r+1) and P(j, r+1)
        return [P(j, r), P(j - 1, r + 1), P(j, r + 1)]

    def down(j, r):    # apex down: P(j, r) and P(j+1, r) over P(j, r+1)
        return [P(j, r), P(j + 1, r), P(j, r + 1)]

    # A run that climbs: each triangle shares an edge with the next (a parsimonious move), up and to the right.
    run = [up(0, 3), down(0, 3), up(1, 2), down(1, 2), up(2, 1), down(2, 1)]
    keys = [9, 10, 11, 12, 1]
    xs = [x for t in run for x, _ in t]
    ys = [y for t in run for _, y in t]
    ox = S / 2 - (min(xs) + max(xs)) / 2
    oy = S / 2 - (min(ys) + max(ys)) / 2
    body = f'<rect width="{S}" height="{S}" fill="{NIGHT}"/>'
    lines = ""
    for k in range(-10, 14):
        y = k * h + oy
        lines += f'<line x1="-100" y1="{y:.1f}" x2="{S + 100}" y2="{y:.1f}"/>'
        x0, y0 = P(k, 0)
        x0 += ox - oy / math.sqrt(3)
        lines += f'<line x1="{x0 - 1200 / 2:.1f}" y1="{-1200 * h / s:.1f}" x2="{x0 + 1200 / 2 * 2:.1f}" y2="{1200 * 2 * h / s:.1f}"/>'
        lines += f'<line x1="{x0 + 1200 / 2:.1f}" y1="{-1200 * h / s:.1f}" x2="{x0 - 1200 / 2 * 2:.1f}" y2="{1200 * 2 * h / s:.1f}"/>'
    body += f'<g stroke="#2A3150" stroke-width="5">{lines}</g>'
    for i, t in enumerate(run):
        fill = GOLD if i == len(run) - 1 else KEY_A[keys[i]]
        body += poly([(x + ox, y + oy) for x, y in t], fill, f'stroke="{NIGHT}" stroke-width="10" stroke-linejoin="round"')
    return svg(body)


# 3. Line Change: Harry Beck, the London Underground diagram (1933) ----------------------------------------
# A route is a diagram, not a map: lines run only flat, upright or at 45 degrees, bends share one radius, and
# a change of line is a ring. Ours: a change of key is a change of line, at a gold interchange.

def line_change():
    w = 132
    body = f'<rect width="{S}" height="{S}" fill="{NIGHT}"/>'
    # A second line, thinner, crossing: the network beyond the route.
    body += (f'<path d="M 700 -40 L 700 330 Q 700 380 665 415 L 330 750 Q 296 784 296 834 L 296 1080" fill="none" '
             f'stroke="{KEY_DEEP[2]}" stroke-width="{w * 0.62:.0f}" stroke-linecap="butt"/>')
    # The route: in from the left on one key, a 45-degree climb, out to the right on the next.
    a = KEY_A[9]
    b = KEY_A[11]
    body += (f'<path d="M -40 742 L 300 742 Q 352 742 389 705 L 512 582" fill="none" stroke="{a}" '
             f'stroke-width="{w}" stroke-linecap="butt" stroke-linejoin="round"/>')
    body += (f'<path d="M 512 582 L 635 459 Q 672 422 724 422 L 1080 422" fill="none" stroke="{b}" '
             f'stroke-width="{w}" stroke-linecap="butt" stroke-linejoin="round"/>')
    # The interchange: Beck's ring, in gold.
    body += f'<circle cx="512" cy="582" r="{w * 0.78:.1f}" fill="{NIGHT}" stroke="{GOLD}" stroke-width="{w * 0.36:.1f}"/>'
    return svg(body)


# 4. The Floor: the lit dance floor (Saturday Night Fever, 1977, at 2001 Odyssey, Brooklyn) ----------------
# A club floor of glass tiles lit from below. Ours keeps what Nick first loved in the Rose Window, the key
# colours as lit glass, and drops the cathedral: a square floor, and a harmonic path lit across it.

def floor(n=4):
    grout = 22
    tile = (S - grout * (n + 1)) / n
    defs = ""
    body = f'<rect width="{S}" height="{S}" fill="#05060A"/>'
    path = {(3, 0): 9, (3, 1): 10, (2, 1): 11, (2, 2): 12, (1, 2): 1, (1, 3): 2, (0, 3): 0} if n == 4 else \
        {(2, 0): 9, (2, 1): 10, (1, 1): 11, (1, 2): 12, (0, 2): 0}
    for r in range(n):
        for c in range(n):
            x = grout + c * (tile + grout)
            y = grout + r * (tile + grout)
            key = (c + (n - 1 - r) + 8) % 12 + 1
            if (r, c) in path:
                k = path[(r, c)]
                base = GOLD if k == 0 else KEY_A[k]
                hot = GOLD_LIGHT if k == 0 else KEY_B[k]
            else:
                base = mix(NIGHT, KEY_DEEP[key], 0.38)
                hot = mix(NIGHT, KEY_DEEP[key], 0.55)
            gid = f"g{r}{c}"
            defs += (f'<radialGradient id="{gid}" cx="0.5" cy="0.5" r="0.75"><stop offset="0" stop-color="{hot}"/>'
                     f'<stop offset="1" stop-color="{base}"/></radialGradient>')
            body += f'<rect x="{x:.1f}" y="{y:.1f}" width="{tile:.1f}" height="{tile:.1f}" rx="10" fill="url(#{gid})"/>'
    return svg(body, defs)


# 5. The Fifth: Jules Antoine Lissajous (1857) ---------------------------------------------------------------
# Two tones a fifth apart (3:2) trace a closed, steady figure; neighbours on the key wheel are a fifth apart,
# so this is the shape of a good hop. Ours: the figure as one ribbon, its colour walking from a key to its
# neighbour, crossing over and under itself.

def fifth():
    body = f'<rect width="{S}" height="{S}" fill="{NIGHT}"/>'
    n = 1200
    pts = []
    for i in range(n + 1):
        t = 2 * math.pi * i / n
        pts.append((S / 2 + 372 * math.sin(3 * t + math.pi / 2), S / 2 + 360 * math.sin(2 * t)))
    w = 70

    def colour(i):
        f = 0.5 - 0.5 * math.cos(2 * math.pi * i / n)
        return mix(KEY_A[9], KEY_A[10], f * 2) if f < 0.5 else mix(KEY_A[10], GOLD, (f - 0.5) * 2)

    def strand(a, b, halo):
        out = ""
        if halo:
            d = " ".join(f"{pts[i % n][0]:.1f},{pts[i % n][1]:.1f}" for i in range(a, b + 1))
            out += f'<polyline points="{d}" fill="none" stroke="{NIGHT}" stroke-width="{w + 30}" stroke-linecap="butt"/>'
        for i in range(a, b):
            (x0, y0), (x1, y1) = pts[i % n], pts[(i + 1) % n]
            out += (f'<line x1="{x0:.1f}" y1="{y0:.1f}" x2="{x1:.1f}" y2="{y1:.1f}" stroke="{colour(i % n)}" '
                    f'stroke-width="{w}" stroke-linecap="round"/>')
        return out

    body += strand(0, n, False)
    # Crossings: where the figure passes over itself, alternate over and under along the ribbon.
    cross = []
    for i in range(0, n, 2):
        for j in range(i + 40, n, 2):
            if abs(pts[i][0] - pts[j][0]) < 9 and abs(pts[i][1] - pts[j][1]) < 9 and (n - (j - i)) > 40:
                if all(abs(i - a) > 30 and abs(j - b) > 30 for a, b in cross):
                    cross.append((i, j))
    for k, (i, j) in enumerate(cross):
        over = i if k % 2 == 0 else j
        body += strand(over - 34, over + 34, True)
    return svg(body)


# 6. Up Next: Solari di Udine's split-flap boards (from 1956) --------------------------------------------
# The board flips to what's next, one flap at a time, and you hear it before you read it. Ours: one flap,
# caught mid-fall from the key that's playing to the next one.

def flap():
    body = f'<rect width="{S}" height="{S}" fill="#101114"/>'
    x0, x1 = 150, S - 150
    top, mid, bot = 150, S / 2, S - 150
    gap = 14
    r = 46
    now, nxt = KEY_A[9], GOLD
    # Upper half: the next key, revealed. Lower half: the key that's playing.
    body += f'<path d="M {x0} {mid - gap / 2} L {x0} {top + r} Q {x0} {top} {x0 + r} {top} L {x1 - r} {top} Q {x1} {top} {x1} {top + r} L {x1} {mid - gap / 2} Z" fill="{nxt}"/>'
    body += f'<path d="M {x0} {mid + gap / 2} L {x0} {bot - r} Q {x0} {bot} {x0 + r} {bot} L {x1 - r} {bot} Q {x1} {bot} {x1} {bot - r} L {x1} {mid + gap / 2} Z" fill="{now}"/>'
    # The falling flap: the playing key's upper half, foreshortened, partway down.
    k = 0.42
    fy = mid - gap / 2 - (mid - top) * k
    inset = 26
    body += poly([(x0 - inset * 0.2, mid - gap / 2), (x1 + inset * 0.2, mid - gap / 2), (x1 - inset, fy), (x0 + inset, fy)],
                 mix(now, "#FFFFFF", 0.12))
    # Hinge pins.
    for x in (x0 - 28, x1 + 28):
        body += f'<rect x="{x - 10}" y="{mid - 10}" width="20" height="20" rx="4" fill="#3A3C42"/>'
    return svg(body)


DIRECTIONS = [
    ("albers", "Interaction of Keys", albers),
    ("tonnetz", "Tonnetz", tonnetz),
    ("line", "Line Change", line_change),
    ("floor", "The Floor", floor),
    ("fifth", "The Fifth", fifth),
    ("flap", "Up Next", flap),
]


def thumbs_sheet(keys):
    """The six at 256 with 64, 40 and 29pt beside them (2x), masked to the squircle, on dark."""
    big, smalls = 256, [128, 80, 58]
    col_w = big + 40 + sum(smalls) + 3 * 20
    cols, rows = 2, (len(keys) + 1) // 2
    w, h = 60 + cols * (col_w + 40), 60 + rows * (big + 90)
    defs, body = "", f'<rect width="{w}" height="{h}" fill="#101318"/>'
    for i, (key, title) in enumerate(keys):
        cx = 60 + (i % cols) * (col_w + 40)
        cy = 40 + (i // cols) * (big + 90)
        png = os.path.join(OUT, f"{key}.png")
        x = cx
        for j, s in enumerate([big] + smalls):
            cid = f"c{i}_{j}"
            y = cy + big - s
            defs += f'<clipPath id="{cid}"><rect x="{x}" y="{y}" width="{s}" height="{s}" rx="{s * 0.2237:.1f}"/></clipPath>'
            body += f'<image xlink:href="{png}" x="{x}" y="{y}" width="{s}" height="{s}" clip-path="url(#{cid})"/>'
            x += s + (40 if j == 0 else 20)
        body += (f'<text x="{cx}" y="{cy + big + 44}" font-family="Helvetica Neue" font-size="28" font-weight="600" '
                 f'fill="#FFFFFF">{i + 1}. {title}</text>')
    src = os.path.join(OUT, "thumbs.svg")
    with open(src, "w") as f:
        f.write(f'<svg {NS} width="{w}" height="{h}" viewBox="0 0 {w} {h}"><defs>{defs}</defs>{body}</svg>')
    subprocess.run(["rsvg-convert", "-o", os.path.join(OUT, "thumbs.png"), src], check=True)


def main():
    wanted = set(sys.argv[1:])
    for key, title, make in DIRECTIONS:
        if wanted and key not in wanted:
            continue
        render(make(), os.path.join(OUT, f"{key}.png"))
        print("rendered", key)
    thumbs_sheet([(k, t) for k, t, _ in DIRECTIONS if os.path.exists(os.path.join(OUT, f"{k}.png"))])
    print("wrote", os.path.join(OUT, "thumbs.png"))


if __name__ == "__main__":
    main()
