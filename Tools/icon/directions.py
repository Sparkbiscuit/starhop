#!/usr/bin/env python3
"""Renders the app icon directions for Nick to pick from (docs/design/icon.md).

    python3 -I Tools/icon/directions.py

Writes build/icon/<direction>-<layer>.png (1024, the Icon Composer layers), build/icon/<direction>.png
(the layers stacked) and build/icon/sheet.png (all directions masked, large and at Home Screen sizes).
Needs rsvg-convert (brew install librsvg) and ffmpeg. Nothing here touches App/Resources: once Nick picks,
make-icon.py builds AppIcon.icon from the chosen direction's layers.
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
C = SIZE / 2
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


NIGHT = "#060911"
GOLD = "#F7B83D"
GOLD_DEEP = "#E08F12"
GOLD_HOT = "#FFF4D6"


def svg(body, defs=""):
    return f'<svg {NS} width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}"><defs>{defs}</defs>{body}</svg>'


# Shared pieces ---------------------------------------------------------------------------------------

def sky(seed, lift=(0.62, 0.36), dust=14, tint=None):
    """Night navy with a soft lift where the light is, an optional faint colour wash, and a little dust."""
    defs = (
        f'<radialGradient id="sky" cx="{lift[0]}" cy="{lift[1]}" r="0.85">'
        f'<stop offset="0" stop-color="{oklch(0.24, 0.045, 268)}"/>'
        f'<stop offset="0.55" stop-color="{oklch(0.15, 0.03, 266)}"/>'
        f'<stop offset="1" stop-color="{oklch(0.10, 0.02, 265)}"/>'
        "</radialGradient>"
    )
    body = '<rect width="1024" height="1024" fill="url(#sky)"/>'
    if tint:
        x, y, r, colour, opacity = tint
        defs += (
            f'<radialGradient id="tint" cx="{x}" cy="{y}" r="{r}" gradientUnits="userSpaceOnUse">'
            f'<stop offset="0" stop-color="{colour}" stop-opacity="{opacity}"/>'
            f'<stop offset="1" stop-color="{colour}" stop-opacity="0"/>'
            "</radialGradient>"
        )
        body += '<rect width="1024" height="1024" fill="url(#tint)"/>'
    rng = random.Random(seed)
    for _ in range(dust):
        x, y = rng.uniform(70, 954), rng.uniform(70, 954)
        body += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{rng.choice([1.8, 2.2, 2.8])}" fill="#FFFFFF" fill-opacity="{rng.uniform(0.18, 0.42):.2f}"/>'
    return svg(body, defs)


def star(uid, cx, cy, core, spike, glow, colour=GOLD, hot=GOLD_HOT, glow_opacity=0.55):
    """A photographic star: a round hot core, a blurred bloom, and four thin diffraction spikes.
    Returns (defs, body)."""
    defs = (
        f'<filter id="blur{uid}" x="-1" y="-1" width="3" height="3"><feGaussianBlur stdDeviation="{glow * 0.32:.1f}"/></filter>'
        f'<filter id="soft{uid}" x="-1" y="-1" width="3" height="3"><feGaussianBlur stdDeviation="{max(1.2, core * 0.05):.1f}"/></filter>'
        f'<radialGradient id="core{uid}" cx="0.5" cy="0.5" r="0.5">'
        f'<stop offset="0" stop-color="#FFFFFF"/><stop offset="0.35" stop-color="{hot}"/>'
        f'<stop offset="0.75" stop-color="{colour}"/><stop offset="1" stop-color="{colour}" stop-opacity="0.0"/>'
        "</radialGradient>"
        f'<linearGradient id="spv{uid}" x1="0" y1="0" x2="0" y2="1">'
        f'<stop offset="0" stop-color="{colour}" stop-opacity="0"/><stop offset="0.5" stop-color="{hot}"/>'
        f'<stop offset="1" stop-color="{colour}" stop-opacity="0"/></linearGradient>'
        f'<linearGradient id="sph{uid}" x1="0" y1="0" x2="1" y2="0">'
        f'<stop offset="0" stop-color="{colour}" stop-opacity="0"/><stop offset="0.5" stop-color="{hot}"/>'
        f'<stop offset="1" stop-color="{colour}" stop-opacity="0"/></linearGradient>'
    )
    w = max(4.0, core * 0.16)
    body = (
        f'<circle cx="{cx}" cy="{cy}" r="{glow}" fill="{colour}" fill-opacity="{glow_opacity}" filter="url(#blur{uid})"/>'
        f'<g filter="url(#soft{uid})">'
        f'<path d="M {cx} {cy - spike} L {cx + w} {cy} L {cx} {cy + spike} L {cx - w} {cy} Z" fill="url(#spv{uid})"/>'
        f'<path d="M {cx - spike} {cy} L {cx} {cy - w} L {cx + spike} {cy} L {cx} {cy + w} Z" fill="url(#sph{uid})"/>'
        "</g>"
        f'<circle cx="{cx}" cy="{cy}" r="{core}" fill="url(#core{uid})"/>'
    )
    return defs, body


def quad_point(p0, p1, p2, t):
    return tuple((1 - t) ** 2 * a + 2 * (1 - t) * t * b + t ** 2 * c for a, b, c in zip(p0, p1, p2))


def tapered(p0, p1, p2, w0, w1, samples=64):
    """A quadratic curve as a filled outline, width w0 at p0 growing to w1 at p2."""
    left, right = [], []
    for i in range(samples + 1):
        t = i / samples
        x, y = quad_point(p0, p1, p2, t)
        dx = 2 * (1 - t) * (p1[0] - p0[0]) + 2 * t * (p2[0] - p1[0])
        dy = 2 * (1 - t) * (p1[1] - p0[1]) + 2 * t * (p2[1] - p1[1])
        n = math.hypot(dx, dy) or 1
        nx, ny = -dy / n, dx / n
        w = (w0 + (w1 - w0) * t ** 0.8) / 2
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    pts = left + right[::-1]
    return "M " + " L ".join(f"{x:.1f} {y:.1f}" for x, y in pts) + " Z"


# Direction 1: Wheel ----------------------------------------------------------------------------------
# The Camelot wheel as an astrolabe dial: twelve stained-glass key segments, and one gold hop across its
# face landing on a bright star at the rim.

def wheel_layers():
    background = sky(12, lift=(0.5, 0.5), dust=10)

    r_in, r_out, gap = 262, 380, 2.4
    defs, body = "", ""
    for n in range(1, 13):
        mid = (n % 12) * 30 - 90
        a0, a1 = math.radians(mid - 15 + gap / 2), math.radians(mid + 15 - gap / 2)
        colour = oklch(0.70, 0.13, camelot_hue(n))
        p = [
            (C + r_out * math.cos(a0), C + r_out * math.sin(a0)),
            (C + r_out * math.cos(a1), C + r_out * math.sin(a1)),
            (C + r_in * math.cos(a1), C + r_in * math.sin(a1)),
            (C + r_in * math.cos(a0), C + r_in * math.sin(a0)),
        ]
        d = (f"M {p[0][0]:.1f} {p[0][1]:.1f} A {r_out} {r_out} 0 0 1 {p[1][0]:.1f} {p[1][1]:.1f} "
             f"L {p[2][0]:.1f} {p[2][1]:.1f} A {r_in} {r_in} 0 0 0 {p[3][0]:.1f} {p[3][1]:.1f} Z")
        defs += (
            f'<radialGradient id="seg{n}" cx="{C}" cy="{C}" r="{r_out}" gradientUnits="userSpaceOnUse">'
            f'<stop offset="{r_in / r_out:.3f}" stop-color="{colour}" stop-opacity="0.42"/>'
            f'<stop offset="1" stop-color="{colour}" stop-opacity="0.78"/></radialGradient>'
        )
        body += f'<path d="{d}" fill="url(#seg{n})"/>'
        body += f'<path d="{d}" fill="none" stroke="{colour}" stroke-opacity="0.85" stroke-width="2.5"/>'
    # Engraved rims and ticks.
    body += f'<circle cx="{C}" cy="{C}" r="{r_out + 20}" fill="none" stroke="#FFFFFF" stroke-opacity="0.24" stroke-width="3"/>'
    body += f'<circle cx="{C}" cy="{C}" r="{r_in - 22}" fill="none" stroke="#FFFFFF" stroke-opacity="0.12" stroke-width="2"/>'
    for i in range(60):
        a = math.radians(i * 6 - 90)
        long = i % 5 == 0
        r0, r1 = r_out + 20, r_out + (40 if long else 31)
        body += (f'<line x1="{C + r0 * math.cos(a):.1f}" y1="{C + r0 * math.sin(a):.1f}" '
                 f'x2="{C + r1 * math.cos(a):.1f}" y2="{C + r1 * math.sin(a):.1f}" stroke="#FFFFFF" '
                 f'stroke-opacity="{0.42 if long else 0.18}" stroke-width="{4 if long else 2.5}" stroke-linecap="round"/>')
    middle = svg(body, defs)

    # The hop: from a small star at 8 o'clock (key 8) on the inner rim, over the centre, to a big gold
    # star at 1 o'clock (key 1) on the outer rim.
    def at(n, r):
        a = math.radians((n % 12) * 30 - 90)
        return (C + r * math.cos(a), C + r * math.sin(a))

    a, b = at(8, 322), at(1, 322)
    ctrl = (300, 300)
    defs = (
        f'<linearGradient id="hop" gradientUnits="userSpaceOnUse" x1="{a[0]:.0f}" y1="{a[1]:.0f}" x2="{b[0]:.0f}" y2="{b[1]:.0f}">'
        f'<stop offset="0" stop-color="{GOLD}" stop-opacity="0.35"/><stop offset="1" stop-color="{GOLD_HOT}"/></linearGradient>'
        '<filter id="hopglow" x="-0.2" y="-0.2" width="1.4" height="1.4"><feGaussianBlur stdDeviation="9"/></filter>'
    )
    path = tapered(a, ctrl, b, 6, 22)
    body = f'<path d="{path}" fill="{GOLD}" fill-opacity="0.45" filter="url(#hopglow)"/><path d="{path}" fill="url(#hop)"/>'
    d1, b1 = star("a", *a, core=22, spike=58, glow=46, glow_opacity=0.45)
    d2, b2 = star("b", *b, core=52, spike=176, glow=110, glow_opacity=0.42)
    front = svg(body + b1 + b2, defs + d1 + d2)
    return background, middle, front


# Direction 2: Hop --------------------------------------------------------------------------------------
# The current idea, made with real light: three stars rising on one leap, the last the brightest.

def hop_layers():
    background = sky(7, lift=(0.7, 0.3), dust=12, tint=(700, 320, 520, oklch(0.55, 0.12, 280), 0.22))
    p0, p2 = (226, 796), (768, 356)
    ctrl = (352, 262)
    defs = (
        f'<linearGradient id="trail" gradientUnits="userSpaceOnUse" x1="{p0[0]}" y1="{p0[1]}" x2="{p2[0]}" y2="{p2[1]}">'
        f'<stop offset="0" stop-color="{GOLD}" stop-opacity="0.15"/><stop offset="0.6" stop-color="{GOLD}" stop-opacity="0.75"/>'
        f'<stop offset="1" stop-color="{GOLD_HOT}"/></linearGradient>'
        '<filter id="trailglow" x="-0.2" y="-0.2" width="1.4" height="1.4"><feGaussianBlur stdDeviation="10"/></filter>'
    )
    path = tapered(p0, ctrl, p2, 5, 22)
    middle = svg(f'<path d="{path}" fill="{GOLD}" fill-opacity="0.35" filter="url(#trailglow)"/><path d="{path}" fill="url(#trail)"/>', defs)
    mid = quad_point(p0, ctrl, p2, 0.5)
    d1, b1 = star("1", *p0, core=24, spike=62, glow=50, glow_opacity=0.4)
    d2, b2 = star("2", round(mid[0], 1), round(mid[1], 1), core=32, spike=96, glow=72, glow_opacity=0.45)
    d3, b3 = star("3", *p2, core=58, spike=200, glow=136, glow_opacity=0.42)
    front = svg(b1 + b2 + b3, d1 + d2 + d3)
    return background, middle, front


# Direction 3: Spectrum -------------------------------------------------------------------------------
# One leap that walks the wheel: the line passes through the key colours (teal, green, lime) and lands
# gold, on one brilliant star. The fewest parts; the boldest at small sizes.

def spectrum_layers():
    background = sky(3, lift=(0.68, 0.32), dust=8, tint=(300, 760, 480, oklch(0.55, 0.11, 190), 0.18))
    p0, p2 = (214, 812), (712, 318)
    ctrl = (250, 330)
    stops = [(0.0, oklch(0.74, 0.15, camelot_hue(1)), 0.0), (0.12, oklch(0.74, 0.15, camelot_hue(1)), 0.85),
             (0.42, oklch(0.78, 0.16, camelot_hue(2)), 1), (0.70, oklch(0.84, 0.17, camelot_hue(3)), 1),
             (1.0, GOLD, 1)]
    defs = (
        f'<linearGradient id="walk" gradientUnits="userSpaceOnUse" x1="{p0[0]}" y1="{p0[1]}" x2="{p2[0]}" y2="{p2[1]}">'
        + "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
        + "</linearGradient>"
        '<filter id="walkglow" x="-0.2" y="-0.2" width="1.4" height="1.4"><feGaussianBlur stdDeviation="16"/></filter>'
    )
    path = tapered(p0, ctrl, p2, 8, 64)
    middle = svg(f'<path d="{path}" fill="url(#walk)" fill-opacity="0.55" filter="url(#walkglow)"/><path d="{path}" fill="url(#walk)"/>', defs)
    d1, b1 = star("s", *p2, core=66, spike=230, glow=150, glow_opacity=0.42)
    front = svg(b1, d1)
    return background, middle, front


DIRECTIONS = [("wheel", "Wheel", wheel_layers), ("hop", "Hop", hop_layers), ("spectrum", "Spectrum", spectrum_layers)]


# Rendering -------------------------------------------------------------------------------------------

def render(svg_text, out, size=SIZE):
    result = subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", out],
                            input=svg_text.encode(), capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode())


def stack(layers):
    inner = "".join(text.split(">", 1)[1].rsplit("</svg>", 1)[0] for text in layers)
    return f'<svg {NS} width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}">{inner}</svg>'


def data_uri(path):
    with open(path, "rb") as f:
        return "data:image/png;base64," + base64.b64encode(f.read()).decode()


def sheet(names):
    """Each direction masked as a Home Screen icon, big, then at 180, 120, 80 and 58 points' worth of pixels."""
    col, big = 620, 520
    width, height = col * len(names) + 60, 1060
    body = f'<rect width="{width}" height="{height}" fill="#1C1C1E"/>'
    defs = ""
    for i, (key, title) in enumerate(names):
        uri = data_uri(os.path.join(OUT, f"{key}.png"))
        x0 = 60 + i * col
        sizes = [(big, x0, 90)]
        x = x0
        for s in (180, 120, 80, 58):
            sizes.append((s, x, 660 + (180 - s)))
            x += s + 26
        for j, (s, x, y) in enumerate(sizes):
            r = s * 0.2237
            defs += f'<clipPath id="m{i}_{j}"><rect x="{x}" y="{y}" width="{s}" height="{s}" rx="{r:.1f}"/></clipPath>'
            body += f'<image href="{uri}" x="{x}" y="{y}" width="{s}" height="{s}" clip-path="url(#m{i}_{j})"/>'
        body += (f'<text x="{x0}" y="60" font-family="Helvetica Neue" font-size="40" font-weight="600" '
                 f'fill="#FFFFFF">{i + 1}. {title}</text>')
    # A light row too: icons sit on bright wallpapers as often as dark ones.
    body += f'<rect x="0" y="900" width="{width}" height="{height - 900}" fill="#D8D4CC"/>'
    for i, (key, _) in enumerate(names):
        uri = data_uri(os.path.join(OUT, f"{key}.png"))
        x, y, s = 60 + i * col, 930, 100
        defs += f'<clipPath id="l{i}"><rect x="{x}" y="{y}" width="{s}" height="{s}" rx="{s * 0.2237:.1f}"/></clipPath>'
        body += f'<image href="{uri}" x="{x}" y="{y}" width="{s}" height="{s}" clip-path="url(#l{i})"/>'
    out = f'<svg {NS} width="{width}" height="{height}" viewBox="0 0 {width} {height}"><defs>{defs}</defs>{body}</svg>'
    result = subprocess.run(["rsvg-convert", "-o", os.path.join(OUT, "sheet.png")], input=out.encode(), capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode())


def main():
    if shutil.which("rsvg-convert") is None:
        sys.exit("rsvg-convert not found: brew install librsvg")
    os.makedirs(OUT, exist_ok=True)
    for key, _, make in DIRECTIONS:
        layers = make()
        for name, text in zip(("background", "middle", "front"), layers):
            render(text, os.path.join(OUT, f"{key}-{name}.png"))
        render(stack(layers), os.path.join(OUT, f"{key}.png"))
    sheet([(key, title) for key, title, _ in DIRECTIONS])
    print(f"wrote {os.path.relpath(OUT, ROOT)}")


if __name__ == "__main__":
    main()
