#!/usr/bin/env python3
"""Icon round 3 (2026-11-29): concepts first, as rough sketches, before any final is crafted.

    python3 -I Tools/icon/round3_concepts.py [key ...]

Nick on round 2: the finished three looked "very generic and plain"; he liked the knot (round 2's The Fifth). What
the knot and the Rose Window share is intricacy: many parts, crossing over and under, colour moving through them.
So every concept here is made of many parts, and most come from crafts where a mechanism or a rule makes the
image (a pendulum, a loom, strings pulled straight, sand on a plate), which code can draw honestly.

Sketches show the idea and the shape only; the material is decided after Nick picks. Writes
build/icon/round3/<key>.png (1024) and build/icon/round3/contact.png.
"""
import math
import os
import random
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import round2 as r2  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "build", "icon", "round3")
S = 1024
NIGHT = r2.NIGHT


def walk(stops, f):
    """A colour f of the way along a list of stops."""
    k = max(0.0, min(1.0, f)) * (len(stops) - 1)
    i = min(int(k), len(stops) - 2)
    return r2.mix(stops[i], stops[i + 1], k - i)


WALK = [r2.KEY_A[9], r2.KEY_A[10], r2.KEY_A[11], r2.KEY_A[12], r2.GOLD]


# 1. The Fifth, drawn: the harmonograph -----------------------------------------------------------------------
# A Victorian drawing machine: two pendulums swing a pen across card, and tuned to a musical interval they draw
# its figure, over and over as they slow, so the lines weave. Tuned to a fifth, 3:2, the interval between
# neighbours on the key wheel. The pen starts on the gold, the song that's playing, and walks the wheel inward
# as the pendulums slow.

def harmonograph():
    n, T, seg = 42000, 330.0, 90
    pts = []
    for i in range(n + 1):
        t = T * i / n
        d = math.exp(-t / 300)
        pts.append((512 + 440 * d * math.sin(3 * t + math.pi / 2), 512 + 430 * d * math.sin(2.0026 * t)))
    body = f'<rect width="{S}" height="{S}" fill="{NIGHT}"/>'
    per = n // seg
    for k in range(seg):
        chunk = pts[k * per:(k + 1) * per + 1]
        d = "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in chunk)
        body += (f'<path d="{d}" fill="none" stroke="{walk(WALK[::-1], k / (seg - 1))}" stroke-width="1.7" '
                 f'stroke-opacity="0.9"/>')
    return r2.svg(body)


# 2. The Fifth, tied: the knot Nick liked from round 2 (round2.fifth), kept as it is for comparison.

def knot():
    return r2.fifth()


def tied():
    """The knot, tied as mizuhiki ties a gift: a flat bundle of parallel cords, each its own colour, crossing over
    and under itself. The bundle is a walk round the key wheel with the gold cord, the song that's playing, in
    the middle of its neighbours."""
    n, pitch, cord = 1440, 15, 14
    cords = [r2.KEY_A[9], r2.KEY_A[10], r2.GOLD, r2.KEY_A[11], r2.KEY_A[12]]
    pts = [(512 + 380 * math.sin(3 * t + math.pi / 2), 512 + 362 * math.sin(2 * t))
           for t in (2 * math.pi * i / n for i in range(n))]

    def normal(i):
        (x0, y0), (x1, y1) = pts[(i - 1) % n], pts[(i + 1) % n]
        dx, dy = x1 - x0, y1 - y0
        m = math.hypot(dx, dy)
        return -dy / m, dx / m

    def path(i0, i1, offset):
        out = []
        for i in range(i0, i1 + 1):
            (x, y), (nx, ny) = pts[i % n], normal(i % n)
            out.append(f"{x + nx * offset:.1f},{y + ny * offset:.1f}")
        return "M" + " L".join(out)

    width = pitch * len(cords)

    def ribbon(i0, i1, halo):
        out = ""
        if halo:
            out += f'<path d="{path(i0, i1, 0)}" fill="none" stroke="{NIGHT}" stroke-width="{width + 22}"/>'
        out += f'<path d="{path(i0, i1, 0)}" fill="none" stroke="#05060A" stroke-width="{width}"/>'
        if halo:
            i0, i1 = i0 - 3, i1 + 3
        for k, colour in enumerate(cords):
            off = (k - (len(cords) - 1) / 2) * pitch
            out += f'<path d="{path(i0, i1, off)}" fill="none" stroke="{colour}" stroke-width="{cord}"/>'
            out += (f'<path d="{path(i0, i1, off - cord * 0.18)}" fill="none" stroke="#FFFFFF" stroke-opacity="0.28" '
                    f'stroke-width="2.5"/>')
        return out

    # Where the centre line crosses itself, then over and under in turn along the cord.
    def cross(a, b, c, d):
        (x1, y1), (x2, y2), (x3, y3), (x4, y4) = a, b, c, d
        den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
        if abs(den) < 1e-9:
            return False
        t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
        u = ((x1 - x3) * (y1 - y2) - (y1 - y3) * (x1 - x2)) / den
        return 0 <= t <= 1 and 0 <= u <= 1

    events = []
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        for j in range(i + 2, n):
            if i == 0 and j == n - 1:
                continue
            c, d = pts[j], pts[(j + 1) % n]
            if max(a[0], b[0]) < min(c[0], d[0]) or max(c[0], d[0]) < min(a[0], b[0]):
                continue
            if max(a[1], b[1]) < min(c[1], d[1]) or max(c[1], d[1]) < min(a[1], b[1]):
                continue
            if cross(a, b, c, d):
                events += [i, j]
    events.sort()
    body = f'<rect width="{S}" height="{S}" fill="{NIGHT}"/>' + ribbon(0, n, False)
    for k, e in enumerate(events):
        if k % 2 == 0:
            body += ribbon(e - 34, e + 34, True)
    return r2.svg(body)


# 3. Strung: Naum Gabo's string constructions, and Mary Everest Boole's curve stitching ----------------------
# Straight threads pulled between two curves make a third curve that nobody drew. Ours: one curve is the song
# that's playing and the other the next one; every thread runs from one song's key colour to the other's, and
# where they cross is the mix.

def strung():
    n = 72
    a0, a1 = r2.KEY_A[9], r2.KEY_A[11]

    def A(s):
        return 760 - 600 * math.cos(math.pi / 2 * s), 250 + 640 * math.sin(math.pi / 2 * s)

    def B(s):
        return 250 + 640 * math.sin(math.pi / 2 * s), 760 - 600 * math.cos(math.pi / 2 * s)

    defs, body = "", f'<rect width="{S}" height="{S}" fill="{NIGHT}"/>'
    for i in range(n + 1):
        s = i / n
        (x1, y1), (x2, y2) = A(s), B(1 - s)
        gid = f"s{i}"
        defs += (f'<linearGradient id="{gid}" gradientUnits="userSpaceOnUse" x1="{x1:.1f}" y1="{y1:.1f}" '
                 f'x2="{x2:.1f}" y2="{y2:.1f}"><stop offset="0" stop-color="{a0}"/><stop offset="0.5" '
                 f'stop-color="{r2.KEY_A[10]}"/><stop offset="1" stop-color="{a1}"/></linearGradient>')
        body += (f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="url(#{gid})" '
                 f'stroke-width="2.4"/>')
    for curve, colour in ((A, a0), (B, a1)):
        d = "M" + " L".join(f"{curve(i / 60)[0]:.1f},{curve(i / 60)[1]:.1f}" for i in range(61))
        body += f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="14" stroke-linecap="round"/>'
    # The thread that's playing now.
    (x1, y1), (x2, y2) = A(0.5), B(0.5)
    body += f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="{r2.GOLD}" stroke-width="7"/>'
    return r2.svg(body, defs)


# 4. Woven: Anni Albers and the Bauhaus weaving workshop ------------------------------------------------------
# A cloth is a rule: each thread goes over one and under the next. Ours: the warp is a walk through neighbouring
# keys, and one gold thread is brocaded over it, a step higher every row, the way a set climbs.

def woven():
    n = 20
    p = S / n
    tw = p * 0.84
    warp = [walk(WALK[:-1], c / (n - 1)) for c in range(n)]
    weft = r2.mix(NIGHT, r2.KEY_DEEP[10], 0.38)
    defs = ('<linearGradient id="v" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="#000" stop-opacity="0.45"/>'
            '<stop offset="0.5" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" '
            'stop-opacity="0.45"/></linearGradient>'
            '<linearGradient id="h" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#000" stop-opacity="0.45"/>'
            '<stop offset="0.5" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" '
            'stop-opacity="0.45"/></linearGradient>')
    body = f'<rect width="{S}" height="{S}" fill="#05060A"/>'

    def cell(c, r, vertical, colour):
        x, y = c * p, r * p
        if vertical:
            box = (x + (p - tw) / 2, y - 1, tw, p + 2)
        else:
            box = (x - 1, y + (p - tw) / 2, p + 2, tw)
        out = f'<rect x="{box[0]:.1f}" y="{box[1]:.1f}" width="{box[2]:.1f}" height="{box[3]:.1f}" fill="{colour}"/>'
        out += (f'<rect x="{box[0]:.1f}" y="{box[1]:.1f}" width="{box[2]:.1f}" height="{box[3]:.1f}" '
                f'fill="url(#{"v" if vertical else "h"})"/>')
        return out

    gold = {}
    for r in range(n):
        start = n - 1 - r - 2
        for c in range(start, start + 4):
            if 0 <= c < n:
                gold[(c, r)] = True
    for r in range(n):
        for c in range(n):
            if (c, r) in gold:
                body += cell(c, r, False, r2.GOLD)
            elif (c + r) % 2 == 0:
                body += cell(c, r, False, weft) + cell(c, r, True, warp[c])
            else:
                body += cell(c, r, True, warp[c]) + cell(c, r, False, weft)
    return r2.svg(body, defs)


# 5. Cloisonné: Meiji enamel on a black ground (Namikawa Yasuyuki, Kyoto) ------------------------------------
# Gold wire bent into the drawing and filled with coloured glass, fired and polished flat, on jet-black enamel.
# Ours: the nebula as bands of key-colour enamel, and the route bent in gold wire across them, with the songs
# as enamel cells set in it and the one that's playing in gold.

def cloisonne():
    wire = r2.GOLD_DEEP
    body = f'<rect width="{S}" height="{S}" fill="#06070B"/>'
    bands = [
        ("M -80 812 C 210 700 380 930 640 800 S 960 700 1110 730", 150, r2.mix(r2.KEY_DEEP[9], r2.KEY_A[9], 0.35)),
        ("M -80 560 C 180 470 420 640 650 540 S 940 380 1110 420", 104, r2.mix(r2.KEY_DEEP[10], r2.KEY_A[10], 0.3)),
        ("M -80 300 C 140 250 330 360 560 280 S 900 150 1110 170", 70, r2.mix(r2.KEY_DEEP[12], r2.KEY_A[12], 0.3)),
    ]
    for d, w, colour in bands:
        body += f'<path d="{d}" fill="none" stroke="{wire}" stroke-width="{w + 16}" stroke-linecap="round"/>'
        body += f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{w}" stroke-linecap="round"/>'
        body += (f'<path d="{d}" fill="none" stroke="{r2.mix(colour, "#FFFFFF", 0.18)}" stroke-width="{w * 0.34:.0f}" '
                 f'stroke-linecap="round" stroke-opacity="0.55"/>')
    stops = [(230, 770, r2.KEY_A[9]), (430, 560, r2.KEY_A[10]), (620, 430, r2.KEY_A[11]), (790, 250, None)]
    route = "M" + " L".join(f"{x},{y}" for x, y, _ in stops)
    body += f'<path d="{route}" fill="none" stroke="{wire}" stroke-width="22" stroke-linejoin="round"/>'
    body += f'<path d="{route}" fill="none" stroke="{r2.GOLD}" stroke-width="9" stroke-linejoin="round"/>'
    for x, y, colour in stops:
        r = 54 if colour is None else 40
        body += f'<circle cx="{x}" cy="{y}" r="{r + 9}" fill="{wire}"/>'
        body += f'<circle cx="{x}" cy="{y}" r="{r}" fill="{r2.GOLD if colour is None else colour}"/>'
    return r2.svg(body)


# 6. Sound figure: Ernst Chladni's plates (1787) ---------------------------------------------------------------
# Sand on a plate gathers where the plate is still when it sounds, and draws the note. Ours: a plate sounding
# two modes at once, drawn in sand, as one chord.

def chladni():
    rnd = random.Random(7)

    def f(x, y):
        a = math.cos(5 * math.pi * x) * math.cos(2 * math.pi * y) - math.cos(2 * math.pi * x) * math.cos(5 * math.pi * y)
        b = math.cos(3 * math.pi * x) * math.cos(1 * math.pi * y) - math.cos(1 * math.pi * x) * math.cos(3 * math.pi * y)
        return a + 0.55 * b

    body = f'<rect width="{S}" height="{S}" fill="{r2.mix(NIGHT, r2.KEY_DEEP[10], 0.25)}"/>'
    grains = []
    for _ in range(170000):
        x, y = rnd.random(), rnd.random()
        if abs(f(x, y)) < 0.05:
            grains.append((x, y))
    for x, y in grains:
        colour = walk(WALK, (x + (1 - y)) / 2)
        body += f'<circle cx="{x * S:.1f}" cy="{y * S:.1f}" r="2.1" fill="{colour}"/>'
    return r2.svg(body)


CONCEPTS = [
    ("harmonograph", "The Fifth, drawn", harmonograph),
    ("knot", "Round 2's knot", knot),
    ("tied", "The Fifth, tied", tied),
    ("strung", "Strung", strung),
    ("woven", "Woven", woven),
    ("cloisonne", "Cloisonné", cloisonne),
    ("chladni", "Sound figure", chladni),
]


def contact(keys):
    big, gap = 300, 40
    cols = 3
    rows = (len(keys) + cols - 1) // cols
    w, h = gap + cols * (big + 58 + 3 * gap), gap + rows * (big + 80)
    defs, body = "", f'<rect width="{w}" height="{h}" fill="#101318"/>'
    for i, (key, title) in enumerate(keys):
        x = gap + (i % cols) * (big + 58 + 3 * gap)
        y = gap + (i // cols) * (big + 80)
        png = os.path.join(OUT, f"{key}.png")
        for j, (s, sx) in enumerate(((big, x), (58, x + big + gap))):
            cid = f"c{i}{j}"
            sy = y + big - s
            defs += f'<clipPath id="{cid}"><rect x="{sx}" y="{sy}" width="{s}" height="{s}" rx="{s * 0.2237:.1f}"/></clipPath>'
            body += f'<image xlink:href="{png}" x="{sx}" y="{sy}" width="{s}" height="{s}" clip-path="url(#{cid})"/>'
        body += (f'<text x="{x}" y="{y + big + 40}" font-family="Helvetica Neue" font-size="26" font-weight="600" '
                 f'fill="#FFFFFF">{i + 1}. {title}</text>')
    src = os.path.join(OUT, "contact.svg")
    with open(src, "w") as f:
        f.write(f'<svg {r2.NS} width="{w}" height="{h}" viewBox="0 0 {w} {h}"><defs>{defs}</defs>{body}</svg>')
    subprocess.run(["rsvg-convert", "-o", os.path.join(OUT, "contact.png"), src], check=True)


DOCS = os.path.join(ROOT, "docs", "design", "icon-round3")
FONT = "Helvetica Neue"

# The board Nick sees. Credits are checked (docs/design/icon.md, "Round 3").
HEADER = ("Icon round 3: concepts first",
          ["Round 2's finals were a few flat shapes, so they read as generic. What the knot you liked shares with the "
           "Rose Window is intricacy: many parts crossing over and under, with colour moving through them. Every "
           "concept here is built that way.",
           "These are sketches of the idea and the shape only. The material comes after you pick."])
CARDS = [
    ("tied", "1. The Fifth, tied",
     "Mizuhiki, the Japanese craft of tying gifts with flat bundles of paper cords. Grown from round 2's knot.",
     [("The idea", "A knot is one line crossing itself, over and under. Tie it with a bundle of cords and every "
                   "colour shows at every crossing."),
      ("Ours", "The knot is the figure of a fifth (3:2), the step between neighbours on the key wheel. The bundle "
               "walks the wheel, with the gold cord, the song that's playing, between its neighbours."),
      ("Material, once picked", "Each cord its own pane of glass, so Liquid Glass lights every strand."),
      ("Watch", "A knot this even can read Celtic, or as racing stripes. Packing the cords tight keeps it a cord.")]),
    ("harmonograph", "2. The Fifth, drawn",
     "The harmonograph, a Victorian drawing machine: pendulums swing a pen across card.",
     [("The idea", "Tuned to a musical interval, the pendulums draw its figure again and again as they slow, so the "
                   "lines weave."),
      ("Ours", "Tuned to a fifth, 3:2. The pen starts on gold, the song that's playing, and walks the key wheel "
               "inward."),
      ("Material, once picked", "Ink on black card, flat under the system's glass, or lines etched in glass."),
      ("Watch", "The most magical large and the most delicate small. It mustn't tip into a screensaver.")]),
    ("woven", "3. Woven",
     "Anni Albers and the Bauhaus weaving workshop.",
     [("The idea", "Cloth is a rule: each thread goes over one and under the next, and the pattern comes from the "
                   "rule."),
      ("Ours", "The warp walks through neighbouring keys, and one gold thread is brocaded over it, a step higher "
               "every row, the way a set climbs."),
      ("Material, once picked", "Thread, close up, with light raking across it."),
      ("Watch", "Small, it can read as a striped scarf.")]),
]
ALSO = [
    ("knot", "Round 2's knot", "The one you liked. Card 1 grows from it."),
    ("strung", "Strung", "Naum Gabo's string constructions. Reads as a radar sweep."),
    ("cloisonne", "Cloisonné", "Meiji enamel on black. The drawing became a progress bar on waves."),
    ("chladni", "Sound figure", "Chladni's sand on a sounding plate. Reads as cells under a microscope."),
]
PICK = ("My pick: 1. It keeps what you liked in the knot, holds its shape at 29pt and suits Liquid Glass. 2 is the "
        "most magical; whichever icon wins, I'd like it in the promo.")


def wrap(text, chars):
    lines, line = [], ""
    for word in text.split():
        if line and len(line) + 1 + len(word) > chars:
            lines.append(line)
            line = word
        else:
            line = f"{line} {word}".strip()
    return lines + ([line] if line else [])


def esc(text):
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def text_block(x, y, text, size, colour, chars, weight=400, leading=1.42):
    out = ""
    for line in wrap(text, chars):
        out += (f'<text x="{x}" y="{y:.0f}" font-family="{FONT}" font-size="{size}" font-weight="{weight}" '
                f'fill="{colour}">{esc(line)}</text>')
        y += size * leading
    return out, y


def squircle_image(png, x, y, s, cid):
    d = f'<clipPath id="{cid}"><rect x="{x}" y="{y}" width="{s}" height="{s}" rx="{s * 0.2237:.1f}"/></clipPath>'
    return d, f'<image xlink:href="{png}" x="{x}" y="{y}" width="{s}" height="{s}" clip-path="url(#{cid})"/>'


def board():
    m, cw, gap, big = 90, 760, 64, 600
    width = 2 * m + 3 * cw + 2 * gap
    defs, body = "", ""
    body += (f'<text x="{m}" y="{m + 52}" font-family="{FONT}" font-size="60" font-weight="700" fill="#FFFFFF">'
             f'{esc(HEADER[0])}</text>')
    y = m + 112
    for para in HEADER[1]:
        b, y = text_block(m, y, para, 30, "#B4BAC6", 150)
        body += b
        y += 8
    top = y + 40
    bottoms = []
    for i, (key, title, credit, notes) in enumerate(CARDS):
        x = m + i * (cw + gap)
        d, b = squircle_image(os.path.join(OUT, f"{key}.png"), x, top, big, f"b{i}")
        defs += d; body += b
        mx = x + big + 30
        for j, s in enumerate((128, 58)):
            d, b = squircle_image(os.path.join(OUT, f"{key}.png"), mx, top + big - (128 + 30 + 58) + j * (128 + 30),
                                  s, f"m{i}{j}")
            defs += d; body += b
        body += (f'<text x="{mx}" y="{top + big + 34}" font-family="{FONT}" font-size="21" fill="#7D8494">'
                 f'64 and 29pt</text>')
        yy = top + big + 92
        body += (f'<text x="{x}" y="{yy}" font-family="{FONT}" font-size="44" font-weight="700" fill="#FFFFFF">'
                 f'{esc(title)}</text>')
        b, yy = text_block(x, yy + 50, credit, 26, "#F6BE45", 54)
        body += b
        yy += 14
        for label, note in notes:
            body += (f'<text x="{x}" y="{yy:.0f}" font-family="{FONT}" font-size="22" font-weight="700" '
                     f'letter-spacing="1.5" fill="#7D8494">{esc(label.upper())}</text>')
            b, yy = text_block(x, yy + 36, note, 28, "#E4E7EE", 50)
            body += b
            yy += 16
        bottoms.append(yy)
    y = max(bottoms) + 30
    body += f'<rect x="{m}" y="{y}" width="{width - 2 * m}" height="2" fill="#2A2F3A"/>'
    y += 70
    body += (f'<text x="{m}" y="{y}" font-family="{FONT}" font-size="34" font-weight="700" fill="#FFFFFF">'
             f'Also sketched, and why not</text>')
    y += 40
    small, colw = 200, (width - 2 * m) // len(ALSO)
    for i, (key, title, why) in enumerate(ALSO):
        x = m + i * colw
        d, b = squircle_image(os.path.join(OUT, f"{key}.png"), x, y, small, f"a{i}")
        defs += d; body += b
        body += (f'<text x="{x + small + 28}" y="{y + 40}" font-family="{FONT}" font-size="30" font-weight="700" '
                 f'fill="#FFFFFF">{esc(title)}</text>')
        b, _ = text_block(x + small + 28, y + 84, why, 26, "#B4BAC6", 26)
        body += b
    y += small + 90
    b, y = text_block(m, y, PICK, 32, "#FFFFFF", 140, weight=600)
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


def main():
    if sys.argv[1:] == ["board"]:
        print("wrote", board())
        return
    wanted = set(sys.argv[1:])
    for key, title, make in CONCEPTS:
        if wanted and key not in wanted:
            continue
        r2.render(make(), os.path.join(OUT, f"{key}.png"))
        print("rendered", key)
    contact([(k, t) for k, t, _ in CONCEPTS if os.path.exists(os.path.join(OUT, f"{k}.png"))])
    print("wrote", os.path.join(OUT, "contact.png"))


if __name__ == "__main__":
    main()
