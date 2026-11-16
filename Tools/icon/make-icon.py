#!/usr/bin/env python3
"""Builds Starhop's placeholder app icon: three gold stars joined by an arcing hop line, on night navy.

    python3 -I Tools/icon/make-icon.py [--preview PATH]

Writes App/Resources/AppIcon.icon, the Icon Composer icon for iOS, iPadOS and macOS (the same shape as
Lagoon Air's, from its Tools/export-icon.sh): a night-sky layer, the hop arcs and the stars, so the system
derives the dark, clear and tinted looks from one source. --preview also writes a flat 1024 PNG of the
three layers stacked, for looking at.

The art is drawn here in code (no hand-made SVG files), so rerun this after changing it and commit the
output. Needs rsvg-convert (brew install librsvg). It's a placeholder: the final icon needs Nick's eye
(docs/spec/design.md, App icon).
"""
import argparse
import json
import math
import os
import random
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ICON = os.path.join(ROOT, "App", "Resources", "AppIcon.icon")
SIZE = 1024

# The brand colours (docs/spec/design.md), converted from OKLCH to sRGB.
NIGHT_NAVY = "#060911"      # oklch(14% 0.02 265)
LIFTED_NAVY = "#101622"     # oklch(20% 0.025 265), the glow behind the stars
STAR_GOLD = "#F7B83D"       # oklch(82% 0.15 80)
STAR_CORE = "#FFF1C9"       # the hot centre of each star
STAR_EDGE = "#E59A1C"       # the gold's deeper rim

# Three stars climbing left to right: the first a known bright star, the last the one you hop to.
# (centre x, centre y, outer radius)
STARS = [
    (250, 716, 84),
    (488, 534, 104),
    (752, 350, 146),
]

NS = 'xmlns="http://www.w3.org/2000/svg"'


def svg(body, defs=""):
    return f'<svg {NS} width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}"><defs>{defs}</defs>{body}</svg>'


def sparkle_path(cx, cy, r, waist=0.2):
    """A four-pointed star with concave sides; `waist` sets how thick the arms are."""
    k = r * waist
    return (
        f"M {cx} {cy - r} "
        f"Q {cx + k} {cy - k} {cx + r} {cy} "
        f"Q {cx + k} {cy + k} {cx} {cy + r} "
        f"Q {cx - k} {cy + k} {cx - r} {cy} "
        f"Q {cx - k} {cy - k} {cx} {cy - r} Z"
    )


def hop_arc(a, b, lift=0.42):
    """A quadratic arc from star a to star b that bows up and to the left, like a hop."""
    (ax, ay, _), (bx, by, _) = a, b
    mx, my = (ax + bx) / 2, (ay + by) / 2
    dx, dy = bx - ax, by - ay
    length = math.hypot(dx, dy)
    nx, ny = dy / length, -dx / length       # the normal pointing up and left
    if ny > 0:
        nx, ny = -nx, -ny
    cx, cy = mx + nx * length * lift, my + ny * length * lift
    return f"M {ax} {ay} Q {cx:.1f} {cy:.1f} {bx} {by}"


def background_layer():
    """Night sky: a soft lift behind the stars and a scatter of faint dust stars."""
    rng = random.Random(265)
    dots = []
    while len(dots) < 46:
        x, y = rng.uniform(60, SIZE - 60), rng.uniform(60, SIZE - 60)
        # Keep the dust off the hero stars.
        if any(math.hypot(x - sx, y - sy) < r * 1.5 for sx, sy, r in STARS):
            continue
        radius = rng.choice([1.6, 2.0, 2.4, 3.0, 3.6])
        opacity = rng.uniform(0.18, 0.5)
        dots.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{radius}" fill="#FFFFFF" fill-opacity="{opacity:.2f}"/>')
    defs = (
        '<radialGradient id="lift" cx="0.6" cy="0.42" r="0.62">'
        f'<stop offset="0" stop-color="{LIFTED_NAVY}"/>'
        f'<stop offset="1" stop-color="{NIGHT_NAVY}"/>'
        "</radialGradient>"
    )
    body = f'<rect width="{SIZE}" height="{SIZE}" fill="url(#lift)"/>' + "".join(dots)
    return svg(body, defs)


def arcs_layer():
    """The hop line: two arcs, brightening toward the target star."""
    defs = (
        f'<linearGradient id="trail" gradientUnits="userSpaceOnUse" x1="{STARS[0][0]}" y1="{STARS[0][1]}" '
        f'x2="{STARS[2][0]}" y2="{STARS[2][1]}">'
        f'<stop offset="0" stop-color="{STAR_GOLD}" stop-opacity="0.55"/>'
        f'<stop offset="1" stop-color="{STAR_GOLD}" stop-opacity="1"/>'
        "</linearGradient>"
    )
    paths = "".join(
        f'<path d="{hop_arc(a, b)}" fill="none" stroke="url(#trail)" stroke-width="20" stroke-linecap="round"/>'
        for a, b in zip(STARS, STARS[1:])
    )
    return svg(paths, defs)


def stars_layer():
    """The three stars, each with a soft glow."""
    defs = [
        '<radialGradient id="glow" cx="0.5" cy="0.5" r="0.5">'
        f'<stop offset="0" stop-color="{STAR_GOLD}" stop-opacity="0.42"/>'
        f'<stop offset="1" stop-color="{STAR_GOLD}" stop-opacity="0"/>'
        "</radialGradient>",
        '<radialGradient id="star" cx="0.5" cy="0.5" r="0.5">'
        f'<stop offset="0" stop-color="{STAR_CORE}"/>'
        f'<stop offset="0.38" stop-color="{STAR_GOLD}"/>'
        f'<stop offset="1" stop-color="{STAR_EDGE}"/>'
        "</radialGradient>",
    ]
    body = []
    for cx, cy, r in STARS:
        body.append(f'<circle cx="{cx}" cy="{cy}" r="{r * 1.25:.1f}" fill="url(#glow)"/>')
        body.append(f'<path d="{sparkle_path(cx, cy, r)}" fill="url(#star)"/>')
    return svg("".join(body), "".join(defs))


def render(svg_text, out):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    result = subprocess.run(["rsvg-convert", "-w", str(SIZE), "-h", str(SIZE), "-o", out],
                            input=svg_text.encode(), capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode())


def hex_to_srgb(hex_colour):
    r, g, b = (int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},1.00000"


def group(layer):
    return {"layers": [layer], "shadow": {"kind": "none", "opacity": 0}, "translucency": {"enabled": False, "value": 0}}


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--preview", help="also write a flat 1024 PNG of the stacked layers here")
    args = parser.parse_args()
    if shutil.which("rsvg-convert") is None:
        sys.exit("rsvg-convert not found: brew install librsvg")

    layers = {"background": background_layer(), "middle": arcs_layer(), "front": stars_layer()}
    shutil.rmtree(ICON, ignore_errors=True)
    for name, text in layers.items():
        render(text, os.path.join(ICON, "Assets", name + ".png"))

    icon = {
        "fill": {"solid": hex_to_srgb(NIGHT_NAVY)},
        # Groups run top to bottom: the stars, the hop arcs, then the sky.
        "groups": [
            group({"glass": False, "image-name": "front.png", "name": "Stars"}),
            group({"glass": False, "image-name": "middle.png", "name": "Hop"}),
            group({"glass": False, "image-name": "background.png", "name": "Sky"}),
        ],
        "supported-platforms": {"squares": "shared"},
    }
    with open(os.path.join(ICON, "icon.json"), "w") as f:
        json.dump(icon, f, indent=2, sort_keys=True)
        f.write("\n")

    if args.preview:
        inner = "".join(text.split(">", 1)[1].rsplit("</svg>", 1)[0] for text in layers.values())
        # Each layer's <defs> ids are unique across layers, so the stack can share one document.
        render(f'<svg {NS} width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}">{inner}</svg>', args.preview)

    print(f"wrote {os.path.relpath(ICON, ROOT)}")


if __name__ == "__main__":
    main()
