#!/usr/bin/env python3
"""Renders the app icon directions for Nick (docs/design/icon.md), round 2.

    python3 -I Tools/icon/directions.py [direction ...]

Round 1 (git history, 20d86bd) was glow, lens flare and gradient: the stock look of generated art. Round 2
starts each direction from a human craft and draws its material, not a glow:

- **One Stroke:** the Camelot wheel brushed in one breath, in metallic gold ink on night paper, a star
  flicked into the gap. Calligraphy: the gesture is the performance.
- **Rose Window:** the Camelot wheel as cathedral glass. Twelve major and twelve minor panes in the key
  colours, leaded, with a gold star at the heart. Glazing: craft you can see light through.
- **Gilded Sky:** Giotto's blue (the Scrovegni Chapel's ultramarine vault strewn with gilded stars), with
  one constellation picked out: the hop. Gilding: a material that catches light instead of emitting it.

Writes build/icon/<key>-{background,middle,front}.png (the Icon Composer layers, 1024), build/icon/<key>.png
(stacked) and build/icon/sheet.png. Needs rsvg-convert. Nothing here touches App/Resources: once Nick picks,
make-icon.py built AppIcon.icon from that direction until 2026-11-29; it's retired, and sand_icon.py --app writes the final icon.
"""
import base64
import math
import os
import random
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "build", "icon")
SIZE = 1024
NS = 'xmlns="http://www.w3.org/2000/svg"'


# Colour ------------------------------------------------------------------------------------------------

def oklch(l, c, h):
    """OKLCH (l in 0..1) to an sRGB hex string, clipped."""
    a, b = c * math.cos(math.radians(h)), c * math.sin(math.radians(h))
    l_ = (l + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m_ = (l - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s_ = (l - 0.0894841775 * a - 1.2914855480 * b) ** 3
    rgb = (
        4.0767416621 * l_ - 3.3077115913 * m_ + 0.2309699292 * s_,
        -1.2684380046 * l_ + 2.6097574011 * m_ - 0.3413193965 * s_,
        -0.0041960863 * l_ - 0.7034186147 * m_ + 1.7076147010 * s_,
    )

    def gamma(x):
        x = min(1.0, max(0.0, x))
        return 12.92 * x if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055

    return "#" + "".join(f"{round(gamma(x) * 255):02X}" for x in rgb)


def camelot_hue(n):
    """The web's key hue (web/src/lib/camelot.ts): 1 teal, 4 gold, 6 red, 10 blue."""
    return (175 - (n - 1) * 30) % 360


def svg(body, defs=""):
    return f'<svg {NS} width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}"><defs>{defs}</defs>{body}</svg>'


def f1(x):
    return f"{x:.1f}"


# Materials (SVG filters) -----------------------------------------------------------------------------

def metal_filter(fid, light="#FFF2CF", grain=0.6, relief=3.5, seed=4, azimuth=230, elevation=40, sheen=0.85, blur=2.5):
    """Lit metal over the shape's own alpha: a soft bevel from its edges plus a fine crinkle, a diffuse pass
    that darkens what faces away and a specular pass that catches the light. Gold leaf and metallic ink."""
    return (
        f'<filter id="{fid}" x="-5%" y="-5%" width="110%" height="110%" color-interpolation-filters="sRGB">'
        f'<feTurbulence type="fractalNoise" baseFrequency="{grain}" numOctaves="2" seed="{seed}" result="g"/>'
        '<feColorMatrix in="g" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  1 0 0 0 0" result="ga"/>'
        f'<feGaussianBlur in="SourceAlpha" stdDeviation="{blur}" result="soft"/>'
        '<feComposite in="soft" in2="ga" operator="arithmetic" k2="1" k3="0.28" result="h"/>'
        f'<feDiffuseLighting in="h" surfaceScale="{relief}" diffuseConstant="1.15" lighting-color="#FFFFFF" result="d">'
        f'<feDistantLight azimuth="{azimuth}" elevation="{elevation + 18}"/></feDiffuseLighting>'
        f'<feSpecularLighting in="h" surfaceScale="{relief}" specularConstant="1.05" specularExponent="16" lighting-color="{light}" result="s">'
        f'<feDistantLight azimuth="{azimuth}" elevation="{elevation}"/></feSpecularLighting>'
        '<feComposite in="s" in2="SourceAlpha" operator="in" result="si"/>'
        '<feComposite in="SourceGraphic" in2="d" operator="arithmetic" k1="1" result="lit"/>'
        f'<feComposite in="lit" in2="si" operator="arithmetic" k2="1" k3="{sheen}" result="o"/>'
        '<feComposite in="o" in2="SourceAlpha" operator="in"/>'
        "</filter>"
    )


def rough_filter(fid, freq=0.035, scale=8, seed=7):
    """Fibrous, uneven edges: what paper does to ink, or a hand to a cut line."""
    return (
        f'<filter id="{fid}" x="-5%" y="-5%" width="110%" height="110%">'
        f'<feTurbulence type="fractalNoise" baseFrequency="{freq}" numOctaves="3" seed="{seed}" result="n"/>'
        f'<feDisplacementMap in="SourceGraphic" in2="n" scale="{scale}" xChannelSelector="R" yChannelSelector="G"/>'
        "</filter>"
    )


def grain_rect(fid, freq, opacity, seed, colour="#FFFFFF", stretch=None, octaves=3):
    """A full-bleed texture: noise turned into a faint wash of one colour."""
    bf = f"{freq}" if stretch is None else f"{freq} {stretch}"
    r, g, b = (int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5))
    defs = (
        f'<filter id="{fid}" x="0" y="0" width="100%" height="100%">'
        f'<feTurbulence type="fractalNoise" baseFrequency="{bf}" numOctaves="{octaves}" seed="{seed}"/>'
        f'<feColorMatrix type="matrix" values="0 0 0 0 {r:.3f}  0 0 0 0 {g:.3f}  0 0 0 0 {b:.3f}  {opacity * 2.2:.3f} 0 0 0 {-opacity * 0.6:.3f}"/>'
        "</filter>"
    )
    return defs, f'<rect width="{SIZE}" height="{SIZE}" filter="url(#{fid})"/>'


# A smooth 1D noise, for how a bristle runs dry.
class Noise1D:
    def __init__(self, rng, n=96):
        self.v = [rng.random() for _ in range(n)]

    def __call__(self, x):
        n = len(self.v)
        i = int(math.floor(x)) % n
        f = x - math.floor(x)
        f = f * f * (3 - 2 * f)
        return self.v[i] * (1 - f) + self.v[(i + 1) % n] * f


def brush(path, width, n, seed, steps=200, dry=0.34, core_to=0.0, colour=("#B8862E", "#E6BE62"), start_jitter=0.012):
    """A loaded brush along path(t) -> (x, y) with width(t): n bristles side by side, each carrying its own ink,
    the outer ones running dry first and breaking up as they do. Returns SVG elements."""
    rng = random.Random(seed)

    def point(t):
        return path(min(1.0, max(0.0, t)))

    def normal(t):
        e = 1e-3
        (x0, y0), (x1, y1) = point(t - e), point(t + e)
        dx, dy = x1 - x0, y1 - y0
        d = math.hypot(dx, dy) or 1
        return -dy / d, dx / d

    out = []
    buckets = {}
    if core_to > 0:
        left, right = [], []
        k = int(steps * core_to)
        for i in range(k + 1):
            t = core_to * i / k
            (x, y), (nx, ny), w = point(t), normal(t), width(t) * 0.42
            left.append((x + nx * w, y + ny * w))
            right.append((x - nx * w, y - ny * w))
        pts = left + right[::-1]
        out.append(f'<path d="M {" L ".join(f"{f1(x)} {f1(y)}" for x, y in pts)} Z" fill="{colour[0]}" fill-opacity="0.9"/>')
        x0, y0 = point(0)
        out.append(f'<circle cx="{f1(x0)}" cy="{f1(y0)}" r="{f1(width(0) * 0.44)}" fill="{colour[0]}" fill-opacity="0.9"/>')

    for i in range(n):
        o = -0.5 + (i + 0.5) / n + rng.uniform(-0.35, 0.35) / n
        edge = abs(o) * 2
        load = 1 - 0.6 * edge ** 2.2 + rng.uniform(-0.14, 0.06)
        t_end = min(1.0, 0.55 + 0.47 * load + rng.uniform(-0.04, 0.04))
        t_start = rng.uniform(0, start_jitter) + (0.02 * edge ** 3)
        noise = Noise1D(rng)
        freq = rng.uniform(16, 30)
        phase = rng.uniform(0, 90)
        alpha = 0.5 + 0.45 * rng.random()
        tone = colour[1] if rng.random() < 0.35 else colour[0]
        prev = None
        for k in range(steps + 1):
            t = k / steps
            if t < t_start or t > t_end:
                prev = None
                continue
            d = max(0.0, min(1.0, (t - (t_end - dry)) / dry))
            visible = noise(t * freq + phase) > (d * 1.25 - 0.45)
            w = width(t)
            (x, y), (nx, ny) = point(t), normal(t)
            p = (x + nx * o * w, y + ny * o * w)
            if visible and prev is not None:
                sw = round(max(1.1, w / n * 2.3 * (1 - 0.45 * d)) * 2) / 2
                op = round(alpha * (1 - 0.55 * d) * 12) / 12
                buckets.setdefault((tone, sw, op), []).append(f"M{f1(prev[0])} {f1(prev[1])}L{f1(p[0])} {f1(p[1])}")
            prev = p if visible else None
    for (tone, sw, op), segs in sorted(buckets.items()):
        out.append(f'<path d="{"".join(segs)}" fill="none" stroke="{tone}" stroke-width="{sw}" stroke-opacity="{op:.2f}" stroke-linecap="round"/>')
    return "".join(out)


def quad_point(p0, p1, p2, t):
    return tuple((1 - t) ** 2 * a + 2 * (1 - t) * t * b + t ** 2 * c for a, b, c in zip(p0, p1, p2))


def data_uri(path):
    with open(path, "rb") as f:
        return "data:image/png;base64," + base64.b64encode(f.read()).decode()


# Direction 1: One Stroke -----------------------------------------------------------------------------

def one_stroke_layers():
    # Night paper: deep navy, mottled like a sheet that took the dye unevenly, with a fibre grain.
    d1, r1 = grain_rect("mottle", 0.0045, 0.05, 21, "#2A3A66", octaves=2)
    d2, r2 = grain_rect("fibre", 0.012, 0.035, 22, "#9AA8C8", stretch=0.16)
    d3, r3 = grain_rect("tooth", 0.8, 0.05, 23, "#FFFFFF")
    defs = (
        '<radialGradient id="paper" cx="0.46" cy="0.44" r="0.78">'
        '<stop offset="0" stop-color="#101A33"/><stop offset="0.6" stop-color="#0A1124"/><stop offset="1" stop-color="#060A16"/>'
        "</radialGradient>" + d1 + d2 + d3
    )
    background = svg('<rect width="1024" height="1024" fill="url(#paper)"/>' + r1 + r2 + r3, defs)

    # The wheel, brushed clockwise from the right, landing heavy and lifting off dry at the top right,
    # leaving a gap where the star is.
    cx, cy = 500, 528
    a0, sweep = math.radians(-18), math.radians(312)

    def ring(t):
        a = a0 + sweep * t
        r = 300 + 9 * math.sin(2 * math.pi * t * 1.4 + 0.6) - 16 * t ** 2
        return cx + r * math.cos(a), cy + r * math.sin(a)

    def ring_width(t):
        if t < 0.04:
            base = 0.72 + 0.28 * (t / 0.04) ** 0.6
        elif t < 0.52:
            base = 1.0 - 0.07 * math.sin(t * 21)
        else:
            base = 1.0 - 0.62 * ((t - 0.52) / 0.48) ** 1.35
        return 118 * base

    stroke = brush(ring, ring_width, 64, seed=8, steps=260, dry=0.36, core_to=0.42)

    # The star: three quick dabs crossing, the way a hand jots a star, flicked into the gap.
    sx, sy = cx + 318 * math.cos(math.radians(-62)), cy + 318 * math.sin(math.radians(-62))
    dabs = ""
    for j, (ang, length) in enumerate(((98, 158), (36, 132), (152, 140))):
        a = math.radians(ang)
        bend = 10 * (1 if j % 2 else -1)

        def dab(t, a=a, length=length, bend=bend):
            u = (t - 0.5) * length
            px, py = sx + u * math.cos(a), sy + u * math.sin(a)
            off = bend * math.sin(math.pi * t)
            return px - off * math.sin(a), py + off * math.cos(a)

        dabs += brush(dab, lambda t: 30 * math.sin(math.pi * min(1, max(0.02, t))) ** 0.75 + 3, 16,
                      seed=30 + j, steps=70, dry=0.25, start_jitter=0.04)

    defs = metal_filter("ink", seed=9) + rough_filter("edge", 0.03, 7, 3)
    middle = svg(f'<g filter="url(#ink)"><g filter="url(#edge)">{stroke}</g></g>', defs)
    defs = metal_filter("ink2", seed=10) + rough_filter("edge2", 0.05, 4, 5)
    front = svg(f'<g filter="url(#ink2)"><g filter="url(#edge2)">{dabs}</g></g>', defs)
    return background, middle, front


# Direction 1b: Finder Chart --------------------------------------------------------------------------
# Star hopping as astronomers draw it: a finder chart, printed as a cyanotype (Prussian blue, the white of
# the paper where the light fell), with the one thing you're looking for stamped in gold foil.

def finder_chart_layers():
    d1, r1 = grain_rect("chem", 0.004, 0.14, 61, "#4F86C9", octaves=4)
    d2, r2 = grain_rect("brushon", 0.0018, 0.16, 62, "#081A3E", stretch=0.014, octaves=3)
    d3, r3 = grain_rect("fibre2", 0.7, 0.06, 63, "#DCE8F7")
    defs = (
        '<radialGradient id="cyan" cx="0.45" cy="0.48" r="0.8">'
        '<stop offset="0" stop-color="#1B4A88"/><stop offset="0.6" stop-color="#12346A"/><stop offset="1" stop-color="#091D45"/>'
        "</radialGradient>" + d1 + d2 + d3
    )
    background = svg('<rect width="1024" height="1024" fill="url(#cyan)"/>' + r1 + r2 + r3, defs)

    paper = "#EAF2FB"
    start, mid, target = (262, 742), (452, 548), (706, 330)
    field_r = 196
    rng = random.Random(5)
    body = ""
    # Graticule: a line of declination and one of right ascension, curving as they do on a chart.
    body += (f'<path d="M -40 600 Q 520 380 1080 470" fill="none" stroke="{paper}" stroke-opacity="0.38" stroke-width="3" stroke-dasharray="3 12" stroke-linecap="round"/>'
             f'<path d="M 560 -40 Q 470 520 600 1080" fill="none" stroke="{paper}" stroke-opacity="0.38" stroke-width="3" stroke-dasharray="3 12" stroke-linecap="round"/>')
    # The eyepiece field around the target, with its reticle and a degree scale.
    tx, ty = target
    body += f'<circle cx="{tx}" cy="{ty}" r="{field_r}" fill="none" stroke="{paper}" stroke-width="5.5"/>'
    for k in range(72):
        a = math.radians(k * 5)
        long = k % 6 == 0
        r0, r1_ = field_r + 6, field_r + (24 if long else 14)
        body += (f'<line x1="{f1(tx + r0 * math.cos(a))}" y1="{f1(ty + r0 * math.sin(a))}" x2="{f1(tx + r1_ * math.cos(a))}" '
                 f'y2="{f1(ty + r1_ * math.sin(a))}" stroke="{paper}" stroke-opacity="{0.9 if long else 0.6}" stroke-width="{3 if long else 2}"/>')
    # Faint field stars, by magnitude.
    placed = [start, mid, target]
    for _ in range(400):
        if len(placed) >= 17:
            break
        x, y = rng.uniform(70, 954), rng.uniform(70, 954)
        if any(math.hypot(x - px, y - py) < 92 for px, py in placed):
            continue
        if abs(math.hypot(x - tx, y - ty) - field_r) < 30:
            continue
        placed.append((x, y))
        body += f'<circle cx="{f1(x)}" cy="{f1(y)}" r="{rng.choice([4.5, 6, 7.5, 9, 11])}" fill="{paper}"/>'
    # The hop: a dotted line from the bright star you know, through the next, into the field.
    def dotted(a, b, bow):
        (ax, ay), (bx, by) = a, b
        mx, my = (ax + bx) / 2, (ay + by) / 2
        dx, dy = bx - ax, by - ay
        length = math.hypot(dx, dy)
        nx, ny = -dy / length, dx / length
        c = (mx + nx * bow, my + ny * bow)
        out = ""
        steps = int(length / 27)
        for i in range(steps + 1):
            tt = i / steps
            x, y = quad_point(a, c, b, tt)
            if math.hypot(x - ax, y - ay) < 72 or math.hypot(x - bx, y - by) < 50:
                continue
            out += f'<circle cx="{f1(x)}" cy="{f1(y)}" r="6.5" fill="{paper}"/>'
        return out
    body += dotted(start, mid, -40) + dotted(mid, target, -50)
    # The stars of the hop: the bright one you know, the next, and the faint target.
    body += f'<circle cx="{start[0]}" cy="{start[1]}" r="48" fill="{paper}"/>'
    body += f'<circle cx="{mid[0]}" cy="{mid[1]}" r="28" fill="{paper}"/>'
    # Bayer letters, set in a book face, as an atlas labels its stars.
    body += (f'<text x="{start[0] + 58}" y="{start[1] + 64}" font-family="Baskerville" font-style="italic" font-size="56" fill="{paper}" fill-opacity="0.85">\u03b1</text>'
             f'<text x="{mid[0] + 38}" y="{mid[1] + 50}" font-family="Baskerville" font-style="italic" font-size="44" fill="{paper}" fill-opacity="0.8">\u03b2</text>')
    defs = rough_filter("bleed", 0.09, 2.5, 64) + '<filter id="soft3"><feGaussianBlur stdDeviation="0.7"/></filter>'
    middle = svg(f'<g filter="url(#soft3)"><g filter="url(#bleed)">{body}</g></g>', defs)

    # The target, stamped in gold foil: a small star in a ring.
    gold = (
        '<linearGradient id="foil" x1="0" y1="0" x2="1" y2="1">'
        '<stop offset="0" stop-color="#F8E0A0"/><stop offset="0.5" stop-color="#D6A548"/><stop offset="1" stop-color="#8E6116"/></linearGradient>'
    )
    stamp = (f'<circle cx="{tx}" cy="{ty}" r="58" fill="none" stroke="url(#foil)" stroke-width="13"/>'
             f'<circle cx="{tx}" cy="{ty}" r="25" fill="url(#foil)"/>')
    defs = gold + metal_filter("foilm", grain=0.9, relief=3, seed=65, sheen=1.1, blur=2)
    front = svg(f'<g filter="url(#foilm)">{stamp}</g>', defs)
    return background, middle, front


# Direction 2: Rose Window ----------------------------------------------------------------------------

def limestone_frame(cx, cy, r_glass):
    """Carved limestone round the window: a roll moulding against the glass, a fillet, then a slab cut into
    voussoirs that runs out to the corners. Warm, pitted, lit from the top left; joints chiselled, grime
    gathered against the glass."""
    r0 = r_glass + 2          # the stone meets the glass here
    r_roll = r0 + 16          # the roll moulding's middle
    r_slab = r0 + 34          # the slab starts outside the fillet

    def ring_path(r):
        return f"M {cx - r} {cy} A {r} {r} 0 1 0 {cx + r} {cy} A {r} {r} 0 1 0 {cx - r} {cy} Z"

    stone_filter = (
        '<filter id="lime" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">'
        '<feTurbulence type="fractalNoise" baseFrequency="0.028" numOctaves="5" seed="71" result="n"/>'
        '<feColorMatrix in="n" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  1 0 0 0 0" result="na"/>'
        '<feGaussianBlur in="SourceAlpha" stdDeviation="7" result="bev"/>'
        '<feComposite in="bev" in2="na" operator="arithmetic" k2="1" k3="0.4" result="h"/>'
        '<feDiffuseLighting in="h" surfaceScale="5" diffuseConstant="1.18" lighting-color="#FFF6EA" result="d">'
        '<feDistantLight azimuth="225" elevation="52"/></feDiffuseLighting>'
        '<feComposite in="SourceGraphic" in2="d" operator="arithmetic" k1="1" result="lit"/>'
        '<feTurbulence type="fractalNoise" baseFrequency="0.32" numOctaves="2" seed="72" result="p"/>'
        '<feColorMatrix in="p" type="matrix" values="0 0 0 0 0.08  0 0 0 0 0.07  0 0 0 0 0.06  -40 0 0 0 14.6" result="pits"/>'
        '<feTurbulence type="fractalNoise" baseFrequency="0.006" numOctaves="3" seed="73" result="w"/>'
        '<feColorMatrix in="w" type="matrix" values="0 0 0 0 0.12  0 0 0 0 0.11  0 0 0 0 0.10  1.6 0 0 0 -0.75" result="weather"/>'
        '<feMerge result="all"><feMergeNode in="lit"/><feMergeNode in="weather"/><feMergeNode in="pits"/></feMerge>'
        '<feComposite in="all" in2="SourceAlpha" operator="in"/>'
        "</filter>"
        '<linearGradient id="limestone" x1="0" y1="0" x2="1" y2="1">'
        '<stop offset="0" stop-color="#CFC4B0"/><stop offset="0.5" stop-color="#ADA391"/><stop offset="1" stop-color="#857C6C"/></linearGradient>'
        f'<radialGradient id="grime" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{r_slab + 120}">'
        f'<stop offset="{r0 / (r_slab + 120):.3f}" stop-color="#0A0907" stop-opacity="0.32"/>'
        f'<stop offset="{(r_slab + 8) / (r_slab + 120):.3f}" stop-color="#0A0907" stop-opacity="0.1"/>'
        '<stop offset="1" stop-color="#0A0907" stop-opacity="0"/></radialGradient>'
        '<radialGradient id="nightfall" cx="0.5" cy="0.5" r="0.75"><stop offset="0.6" stop-color="#05070D" stop-opacity="0"/>'
        '<stop offset="1" stop-color="#05070D" stop-opacity="0.38"/></radialGradient>'
    )
    slab = f'<path d="M 0 0 H 1024 V 1024 H 0 Z {ring_path(r_slab)}" fill="url(#limestone)" fill-rule="evenodd"/>'
    fillet = f'<path d="{ring_path(r_slab)} {ring_path(r_roll + 9)}" fill="url(#limestone)" fill-rule="evenodd"/>'
    roll = f'<circle cx="{cx}" cy="{cy}" r="{r_roll}" fill="none" stroke="url(#limestone)" stroke-width="18"/>'
    # Voussoirs: radial joints through the slab, and the corner blocks' own joints.
    joints = ""
    for i in range(16):
        a = math.radians(i * 22.5 + 11.25)
        x0, y0 = cx + r_slab * math.cos(a), cy + r_slab * math.sin(a)
        x1, y1 = cx + 760 * math.cos(a), cy + 760 * math.sin(a)
        joints += f'<line x1="{f1(x0)}" y1="{f1(y0)}" x2="{f1(x1)}" y2="{f1(y1)}"/>'
    for i in range(32):
        a = math.radians(i * 11.25)
        x0, y0 = cx + (r_roll - 9) * math.cos(a), cy + (r_roll - 9) * math.sin(a)
        x1, y1 = cx + r_slab * math.cos(a), cy + r_slab * math.sin(a)
        joints += f'<line x1="{f1(x0)}" y1="{f1(y0)}" x2="{f1(x1)}" y2="{f1(y1)}" stroke-width="1.6"/>'
    highlights = joints.replace("<line ", '<line transform="translate(1.6 1.6)" ')
    return (
        "<defs>" + stone_filter + "</defs>"
        f'<g filter="url(#lime)">{slab}</g><g filter="url(#lime)">{fillet}</g><g filter="url(#lime)">{roll}</g>'
        f'<g stroke="#EFE7DA" stroke-opacity="0.35" stroke-width="1.4">{highlights}</g>'
        f'<g stroke="#2A251F" stroke-opacity="0.9" stroke-width="3.6">{joints}</g>'
        f'<path d="M 0 0 H 1024 V 1024 H 0 Z {ring_path(r0)}" fill="url(#grime)" fill-rule="evenodd"/>'
        f'<rect width="1024" height="1024" fill="url(#nightfall)"/>'
    )


def rose_window_layers(heart="star", full=False, stone=False):
    cx = cy = 512
    # Full: the window fills the icon. Its rings are remapped outward (the heart grows by about 43%) and the
    # four corners are glazed as spandrels, the way a rose window sits in a square frame.
    stops = [(0, 0), (144, 206), (150, 214), (236, 296), (243, 304), (248, 308), (402, 484), (408, 492), (424, 506), (460, 546)]
    if stone:
        # Framed: the window a little smaller than full bleed, set in carved limestone that runs to the edges.
        full = True
        stops = [(0, 0), (144, 186), (150, 193), (236, 270), (243, 277), (248, 282), (402, 426), (408, 432), (424, 446), (460, 480)]

    def M(r):
        if not full:
            return r
        for (a0, b0), (a1, b1) in zip(stops, stops[1:]):
            if r <= a1:
                return b0 + (r - a0) * (b1 - b0) / (a1 - a0)
        return r

    k = M(144) / 144

    def pol(r, deg):
        a = math.radians(deg - 90)
        r = M(r)
        return cx + r * math.cos(a), cy + r * math.sin(a)

    # The wall: dark, cool stone with a little tooth, darker toward the corners.
    d1, r1 = grain_rect("stone", 0.018, 0.05, 41, "#2E3548", octaves=4)
    d2, r2 = grain_rect("grit", 0.9, 0.04, 42, "#FFFFFF")
    defs = (
        '<radialGradient id="wall" cx="0.5" cy="0.5" r="0.72">'
        '<stop offset="0.55" stop-color="#0B0F1A"/><stop offset="1" stop-color="#04060B"/></radialGradient>' + d1 + d2
    )
    background = svg('<rect width="1024" height="1024" fill="url(#wall)"/>' + r1 + r2, defs)

    # Glass. Each pane is lit from behind, brightest in its middle. One shared mottle darkens it unevenly,
    # as hand-blown glass is uneven, and a few seeds (bubbles) catch the light.
    gdefs = (
        '<filter id="glass" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">'
        '<feTurbulence type="fractalNoise" baseFrequency="0.016" numOctaves="3" seed="12" result="m"/>'
        '<feColorMatrix in="m" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 0.85 -0.32" result="ma"/>'
        '<feFlood flood-color="#000000" result="k"/><feComposite in="k" in2="ma" operator="in" result="dark"/>'
        '<feComposite in="dark" in2="SourceAlpha" operator="in" result="darkin"/>'
        '<feTurbulence type="fractalNoise" baseFrequency="0.5" numOctaves="1" seed="14" result="b"/>'
        '<feColorMatrix in="b" type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 12 -9.0" result="seeds"/>'
        '<feComposite in="seeds" in2="SourceAlpha" operator="in" result="seedsin"/>'
        '<feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="darkin"/><feMergeNode in="seedsin"/></feMerge>'
        "</filter>"
    )
    panes, lead, paint = "", "", ""
    for n in range(1, 13):
        phi = (n % 12) * 30
        hue = camelot_hue(n)
        # Major: a lancet petal from 248 to the pointed arch at 402.
        gdefs += (
            f'<radialGradient id="b{n}" gradientUnits="userSpaceOnUse" cx="{f1(pol(330, phi)[0])}" cy="{f1(pol(330, phi)[1])}" r="{f1(104 * (1.25 if full else 1))}">'
            f'<stop offset="0" stop-color="{oklch(0.74, 0.16, hue)}"/><stop offset="0.6" stop-color="{oklch(0.58, 0.17, hue)}"/>'
            f'<stop offset="1" stop-color="{oklch(0.40, 0.14, hue)}"/></radialGradient>'
        )

        def petal(inset):
            p1, p2 = pol(248 + inset, phi - 14.2 + inset * 0.08), pol(248 + inset, phi + 14.2 - inset * 0.08)
            p3, p4 = pol(352, phi + 13.2 - inset * 0.09), pol(352, phi - 13.2 + inset * 0.09)
            apex = pol(402 - inset * 1.4, phi)
            c3, c4 = pol(394 - inset, phi + 12.5 - inset * 0.09), pol(394 - inset, phi - 12.5 + inset * 0.09)
            r_in = f1(M(248 + inset))
            return (f"M {f1(p1[0])} {f1(p1[1])} A {r_in} {r_in} 0 0 1 {f1(p2[0])} {f1(p2[1])} L {f1(p3[0])} {f1(p3[1])} "
                    f"Q {f1(c3[0])} {f1(c3[1])} {f1(apex[0])} {f1(apex[1])} Q {f1(c4[0])} {f1(c4[1])} {f1(p4[0])} {f1(p4[1])} Z")

        panes += f'<path d="{petal(0)}" fill="url(#b{n})"/>'
        lead += f'<path d="{petal(0)}"/>'
        # A painter's trace line inside each petal (grisaille), and a small painted roundel near its tip.
        paint += f'<path d="{petal(16)}"/>'
        # Minor: a rounded pane from 150 to 236, deeper.
        gdefs += (
            f'<radialGradient id="a{n}" gradientUnits="userSpaceOnUse" cx="{f1(pol(194, phi)[0])}" cy="{f1(pol(194, phi)[1])}" r="{f1(64 * (1.2 if full else 1))}">'
            f'<stop offset="0" stop-color="{oklch(0.64, 0.16, hue)}"/><stop offset="1" stop-color="{oklch(0.34, 0.12, hue)}"/></radialGradient>'
        )
        q1, q2 = pol(150, phi - 13.6), pol(150, phi + 13.6)
        q3, q4 = pol(236, phi + 13.9), pol(236, phi - 13.9)
        d = (f"M {f1(q1[0])} {f1(q1[1])} A {f1(M(150))} {f1(M(150))} 0 0 1 {f1(q2[0])} {f1(q2[1])} L {f1(q3[0])} {f1(q3[1])} "
             f"A {f1(M(236))} {f1(M(236))} 0 0 0 {f1(q4[0])} {f1(q4[1])} Z")
        panes += f'<path d="{d}" fill="url(#a{n})"/>'
        lead += f'<path d="{d}"/>'
        # The spandrel between two arches: night-blue glass.
        s1, s2, s3 = pol(352, phi + 14.8), pol(406, phi + 15), pol(352, phi + 15.2)
        sm = pol(398, phi + 15)
        panes += f'<path d="M {f1(s1[0])} {f1(s1[1])} Q {f1(sm[0])} {f1(sm[1])} {f1(s2[0])} {f1(s2[1])} Q {f1(sm[0])} {f1(sm[1])} {f1(s3[0])} {f1(s3[1])} Z" fill="#1A2C5C"/>'
    # The heart: night glass for the star to sit in.
    gdefs += (
        '<radialGradient id="heart" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#2A4176"/>'
        '<stop offset="1" stop-color="#101D40"/></radialGradient>'
    )
    panes += f'<circle cx="{cx}" cy="{cy}" r="{f1(M(142))}" fill="url(#heart)"/>'
    panes += f'<circle cx="{cx}" cy="{cy}" r="{f1(M(243))}" fill="none" stroke="#1A2C5C" stroke-width="12"/>'
    lead += f'<circle cx="{cx}" cy="{cy}" r="{f1(M(144))}"/><circle cx="{cx}" cy="{cy}" r="{f1(M(243))}"/><circle cx="{cx}" cy="{cy}" r="{f1(M(408))}"/>'
    if full and not stone:
        # The spandrels: night glass in the four corners, each split by a lead from the circle to the corner.
        ro = M(408)
        panes = (f'<path d="M 0 0 H 1024 V 1024 H 0 Z M {cx - ro} {cy} A {ro} {ro} 0 1 0 {cx + ro} {cy} A {ro} {ro} 0 1 0 {cx - ro} {cy} Z" '
                 'fill="#13224A" fill-rule="evenodd"/>') + panes
        for deg in (45, 135, 225, 315):
            a, b = pol(408, deg), (cx + 760 * math.sin(math.radians(deg)), cy - 760 * math.cos(math.radians(deg)))
            lead += f'<line x1="{f1(a[0])}" y1="{f1(a[1])}" x2="{f1(b[0])}" y2="{f1(b[1])}"/>'
    for n in range(12):
        a, b = pol(144, n * 30 + 15), pol(150, n * 30 + 15)
        lead += f'<line x1="{f1(a[0])}" y1="{f1(a[1])}" x2="{f1(b[0])}" y2="{f1(b[1])}"/>'
    # The stone that holds it: a thin carved ring, the same stone as the wall, a shade lighter.
    sd, sr = grain_rect("ringgrain", 0.05, 0.08, 43, "#000000", octaves=3)
    frame = "" if full else (
        f'<circle cx="{cx}" cy="{cy}" r="424" fill="none" stroke="#1C2232" stroke-width="30"/>'
        f'<circle cx="{cx}" cy="{cy}" r="410" fill="none" stroke="#2A3245" stroke-width="2"/>'
    )
    gdefs += rough_filter("cut", 0.09, 1.4, 17) + rough_filter("brushpaint", 0.12, 1.0, 19) + sd
    middle = svg(
        f'<g filter="url(#cut)">{frame}</g>'
        f'<g filter="url(#glass)"><g filter="url(#cut)">{panes}</g></g>'
        f'<g fill="none" stroke="#0A0806" stroke-opacity="0.32" stroke-width="2.5" filter="url(#brushpaint)">{paint}</g>'
        f'<g filter="url(#cut)"><g fill="none" stroke="#07080B" stroke-width="11" stroke-linejoin="round">{lead}</g>'
        f'<g fill="none" stroke="#3A4152" stroke-opacity="0.55" stroke-width="1.6" stroke-linejoin="round" transform="translate(-1.2 -1.2)">{lead}</g></g>'
        + (limestone_frame(cx, cy, M(408)) if stone else ""),
        gdefs,
    )

    # The heart, in gold glass (silver stain), leaded in: one star, or the hop (three stars on a painted line).
    def star_path(sx, sy, size):
        pts = []
        for k in range(16):
            r = size if k % 4 == 0 else (size * 0.71 if k % 4 == 2 else size * (0.375 if size > 80 else 0.44))
            a = math.radians(k * 22.5 - 90)
            pts.append((sx + r * math.cos(a), sy + r * math.sin(a)))
        return "M " + " L ".join(f"{f1(x)} {f1(y)}" for x, y in pts) + " Z"

    fdefs = (
        '<radialGradient id="stain" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FFF0BE"/>'
        '<stop offset="0.4" stop-color="#F6BE45"/><stop offset="1" stop-color="#C47A10"/></radialGradient>'
        + rough_filter("cut2", 0.09, 1.2, 23)
        + '<filter id="glass2" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">'
        '<feTurbulence type="fractalNoise" baseFrequency="0.03" numOctaves="2" seed="25" result="m"/>'
        '<feColorMatrix in="m" type="matrix" values="0 0 0 0 0.35  0 0 0 0 0.18  0 0 0 0 0  0 0 0 0.9 -0.35" result="ma"/>'
        '<feComposite in="ma" in2="SourceAlpha" operator="in" result="mi"/>'
        '<feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="mi"/></feMerge></filter>'
    )
    if heart == "hop":
        stars = [(cx + (x - cx) * k, cy + (y - cy) * k, r * k) for x, y, r in ((436, 588, 38), (498, 516, 46), (568, 452, 54))]
        (ax, ay, _), (bx, by, _), (ex, ey, _) = stars
        line = (f"M {f1(ax)} {f1(ay)} Q {f1(ax + 10 * k)} {f1(ay - 52 * k)} {f1(bx)} {f1(by)} "
                f"Q {f1(bx + 22 * k)} {f1(by - 52 * k)} {f1(ex)} {f1(ey)}")
        shapes = "".join(f'<path d="{star_path(x, y, r)}" fill="url(#stain)" filter="url(#glass2)"/>' for x, y, r in stars)
        leads = "".join(f'<path d="{star_path(x, y, r)}"/>' for x, y, r in stars)
        front = svg(
            f'<g filter="url(#cut2)">'
            f'<path d="{line}" fill="none" stroke="#07080B" stroke-width="{f1(21 * k ** 0.6)}" stroke-linecap="round"/>'
            f'<path d="{line}" fill="none" stroke="#EDB040" stroke-width="{f1(10 * k ** 0.6)}" stroke-linecap="round"/>'
            f'{shapes}<g fill="none" stroke="#07080B" stroke-width="8" stroke-linejoin="round">{leads}</g></g>',
            fdefs,
        )
    else:
        d = star_path(cx, cy, 112 * k)
        front = svg(
            f'<g filter="url(#cut2)"><path d="{d}" fill="url(#stain)" filter="url(#glass2)"/>'
            f'<path d="{d}" fill="none" stroke="#07080B" stroke-width="10" stroke-linejoin="round"/></g>',
            fdefs,
        )
    return background, middle, front


# Direction 3: Gilded Sky -----------------------------------------------------------------------------

def eight_point(cx, cy, r, rot=0.0):
    pts = []
    for k in range(16):
        a = math.radians(k * 22.5 + rot - 90)
        if k % 2:
            rr = r * 0.34
        else:
            rr = r if (k // 2) % 2 == 0 else r * 0.7
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return "M " + " L ".join(f"{f1(x)} {f1(y)}" for x, y in pts) + " Z"


def gilded_sky_layers():
    # Ultramarine laid over plaster: a deep violet-blue, uneven where the brush went, with a fine tooth and the
    # faintest craquelure.
    d1, r1 = grain_rect("wash", 0.006, 0.07, 51, "#3E54C8", octaves=3)
    d2, r2 = grain_rect("plaster", 0.85, 0.06, 52, "#C8D2FF")
    d3, r3 = grain_rect("brushwork", 0.003, 0.05, 53, "#0A0F38", stretch=0.02, octaves=2)
    defs = (
        '<radialGradient id="vault" cx="0.42" cy="0.38" r="0.8">'
        '<stop offset="0" stop-color="#1F2C86"/><stop offset="0.55" stop-color="#16206A"/><stop offset="1" stop-color="#0C1243"/>'
        "</radialGradient>" + d1 + d2 + d3
    )
    background = svg('<rect width="1024" height="1024" fill="url(#vault)"/>' + r1 + r3 + r2, defs)

    # The strewn stars, painted by hand: none quite the same size or angle.
    rng = random.Random(9)
    hero = [(258, 770, 50), (452, 572, 72), (722, 330, 128)]
    field = []
    tries = 0
    while len(field) < 26 and tries < 5000:
        tries += 1
        x, y = rng.uniform(90, 934), rng.uniform(90, 934)
        r = rng.choice([11, 12, 14, 16, 18])
        if any(math.hypot(x - hx, y - hy) < hr + r + 46 for hx, hy, hr in hero):
            continue
        if any(math.hypot(x - fx, y - fy) < 120 for fx, fy, _ in field):
            continue
        field.append((x, y, r))
    small = "".join(f'<path d="{eight_point(x, y, r, rng.uniform(-9, 9))}"/>' for x, y, r in field)

    gold = (
        '<linearGradient id="leaf" x1="0" y1="0" x2="1" y2="1">'
        '<stop offset="0" stop-color="#F6DE97"/><stop offset="0.45" stop-color="#D2A146"/><stop offset="1" stop-color="#8A5E14"/>'
        "</linearGradient>"
    )
    defs = gold + metal_filter("gild", grain=0.7, relief=3, seed=31) + rough_filter("brushed", 0.08, 2.5, 32)
    middle = svg(f'<g filter="url(#gild)"><g fill="url(#leaf)" filter="url(#brushed)">{small}</g></g>', defs)

    # The constellation: three stars joined by a line incised in the gilding.
    (ax, ay, _), (bx, by, _), (cx, cy, _) = hero
    line = (f'<path d="M {ax} {ay} Q {ax + 40} {ay - 150} {bx} {by} Q {bx + 60} {by - 170} {cx} {cy}" fill="none" '
            'stroke="url(#leaf)" stroke-width="10" stroke-linecap="round"/>')
    stars = "".join(f'<path d="{eight_point(x, y, r, rot)}" fill="url(#leaf)"/>' for (x, y, r), rot in zip(hero, (4, -6, 0)))
    bosses = "".join(f'<circle cx="{x}" cy="{y}" r="{r * 0.22:.1f}" fill="url(#dome)"/><circle cx="{x}" cy="{y}" r="{r * 0.22:.1f}" fill="none" stroke="#7A520F" stroke-opacity="0.7" stroke-width="2"/>' for x, y, r in hero)
    gold += ('<radialGradient id="dome" cx="0.38" cy="0.34" r="0.7"><stop offset="0" stop-color="#FFF1C2"/>'
             '<stop offset="0.5" stop-color="#DDAE55"/><stop offset="1" stop-color="#94661A"/></radialGradient>')
    defs = gold + metal_filter("gild2", grain=0.6, relief=6, seed=33, sheen=1.15, blur=3.5) + rough_filter("brushed2", 0.05, 3, 34)
    front = svg(f'<g filter="url(#gild2)"><g filter="url(#brushed2)">{line}{stars}{bosses}</g></g>', defs)
    return background, middle, front


DIRECTIONS = [
    ("rose", "Rose Window", rose_window_layers),
    ("rosehop", "Rose Window, the hop", lambda: rose_window_layers("hop")),
    ("rosefull", "Rose Window, full bleed", lambda: rose_window_layers("hop", full=True)),
    ("rosestone", "Rose Window, in stone", lambda: rose_window_layers("hop", stone=True)),
    ("gilded", "Gilded Sky", gilded_sky_layers),
    ("finder", "Finder Chart", finder_chart_layers),
]
# Tried and dropped (docs/design/icon.md): One Stroke. Render it with `directions.py stroke`.
REJECTED = [("stroke", "One Stroke", one_stroke_layers)]


# Rendering -------------------------------------------------------------------------------------------

def render(svg_text, out, size=SIZE):
    result = subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", out],
                            input=svg_text.encode(), capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode()[:2000])


def stack_pngs(key):
    """Stacks the three rendered layers (each layer's filters need their own document)."""
    layers = [os.path.join(OUT, f"{key}-{name}.png") for name in ("background", "middle", "front")]
    result = subprocess.run(
        ["ffmpeg", "-loglevel", "error", "-y", "-i", layers[0], "-i", layers[1], "-i", layers[2],
         "-filter_complex", "[0][1]overlay[a];[a][2]overlay", os.path.join(OUT, f"{key}.png")],
        capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode()[:2000])


def sheet(names, out_name="sheet.png"):
    """Each direction masked as a Home Screen icon, big, then at 180, 120, 80 and 58 pixels, and on a light
    wallpaper. The SVG sits beside the PNGs and links them by name, so nothing is inlined."""
    col, big = 620, 520
    width, height = col * len(names) + 60, 1060
    body = f'<rect width="{width}" height="{height}" fill="#1C1C1E"/>'
    defs = ""
    for i, (key, title) in enumerate(names):
        href = f"{key}.png"
        x0 = 60 + i * col
        sizes = [(big, x0, 90)]
        x = x0
        for s in (180, 120, 80, 58):
            sizes.append((s, x, 660 + (180 - s)))
            x += s + 26
        for j, (s, x, y) in enumerate(sizes):
            defs += f'<clipPath id="m{i}_{j}"><rect x="{x}" y="{y}" width="{s}" height="{s}" rx="{s * 0.2237:.1f}"/></clipPath>'
            body += f'<image href="{href}" x="{x}" y="{y}" width="{s}" height="{s}" clip-path="url(#m{i}_{j})"/>'
        body += (f'<text x="{x0}" y="60" font-family="Helvetica Neue" font-size="40" font-weight="600" '
                 f'fill="#FFFFFF">{i + 1}. {title}</text>')
    body += f'<rect x="0" y="900" width="{width}" height="{height - 900}" fill="#D8D4CC"/>'
    for i, (key, _) in enumerate(names):
        x, y, s = 60 + i * col, 930, 100
        defs += f'<clipPath id="l{i}"><rect x="{x}" y="{y}" width="{s}" height="{s}" rx="{s * 0.2237:.1f}"/></clipPath>'
        body += f'<image href="{key}.png" x="{x}" y="{y}" width="{s}" height="{s}" clip-path="url(#l{i})"/>'
    src = os.path.join(OUT, out_name.replace(".png", ".svg"))
    with open(src, "w") as f:
        f.write(f'<svg {NS} width="{width}" height="{height}" viewBox="0 0 {width} {height}"><defs>{defs}</defs>{body}</svg>')
    result = subprocess.run(["rsvg-convert", "-o", os.path.join(OUT, out_name), src], capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode()[:2000])


ICTOOL = "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
RENDITIONS = ["Default", "Dark", "ClearLight", "ClearDark", "TintedLight", "TintedDark"]


def write_icon(key, fill="#05070D"):
    """build/icon/<key>.icon: the three layers as Icon Composer groups. The front (the gold glass) is
    Liquid Glass; the panes and the wall stay as drawn."""
    import json
    root = os.path.join(OUT, f"{key}.icon")
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(os.path.join(root, "Assets"))
    for name in ("background", "middle", "front"):
        shutil.copy(os.path.join(OUT, f"{key}-{name}.png"), os.path.join(root, "Assets", f"{name}.png"))
    r, g, b = (int(fill[i:i + 2], 16) / 255 for i in (1, 3, 5))

    def group(image, name, is_glass, shadow):
        return {"layers": [{"glass": is_glass, "image-name": image, "name": name}],
                "shadow": {"kind": shadow, "opacity": 0.5 if shadow != "none" else 0},
                "translucency": {"enabled": False, "value": 0}}

    icon = {
        "fill": {"solid": f"srgb:{r:.5f},{g:.5f},{b:.5f},1.00000"},
        "groups": [group("front.png", "Heart", True, "neutral"), group("middle.png", "Window", False, "neutral"),
                   group("background.png", "Wall", False, "none")],
        "supported-platforms": {"squares": "shared"},
    }
    with open(os.path.join(root, "icon.json"), "w") as f:
        json.dump(icon, f, indent=2, sort_keys=True)
        f.write("\n")
    return root


def glass_previews(key, size=512):
    root = write_icon(key)
    for rendition in RENDITIONS:
        out = os.path.join(OUT, "glass", f"{key}-{rendition}.png")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        subprocess.run([ICTOOL, root, "--export-image", "--output-file", out, "--platform", "iOS",
                        "--rendition", rendition, "--width", str(size), "--height", str(size), "--scale", "1"],
                       capture_output=True, check=True)


def main():
    if shutil.which("rsvg-convert") is None:
        sys.exit("rsvg-convert not found: brew install librsvg")
    os.makedirs(OUT, exist_ok=True)
    wanted = set(sys.argv[1:])
    for key, _, make in DIRECTIONS + REJECTED:
        if (wanted and key not in wanted) or (not wanted and (key, _, make) in REJECTED):
            continue
        for name, text in zip(("background", "middle", "front"), make()):
            render(text, os.path.join(OUT, f"{key}-{name}.png"))
        stack_pngs(key)
        if key.startswith("rose"):
            glass_previews(key)
        print(f"rendered {key}")
    if all(os.path.exists(os.path.join(OUT, f"{key}.png")) for key, _, _ in DIRECTIONS):
        sheet([(key, title) for key, title, _ in DIRECTIONS])
        print("wrote build/icon/sheet.png")


if __name__ == "__main__":
    main()
