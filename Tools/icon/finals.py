#!/usr/bin/env python3
"""The final icon directions for Nick's pick (docs/design/icon.md, The final pick): each rendered through
Xcode's own Icon Composer renderer and shown where it lives, on an iPhone Home Screen (light and dark) and in
the Mac's Dock.

    python3 -I Tools/icon/finals.py

Renders the directions with directions.py first, writes each as an .icon under build/icon/, renders its
looks with ictool, and composes docs/design/icon-finals/<key>.png plus small.png (all three at 29pt to 64pt).
The other apps in the mockups are blank tiles on purpose: no one else's icons are drawn.
Needs rsvg-convert, ffmpeg and Xcode.
"""

import importlib.util
import itertools
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BUILD = os.path.join(ROOT, "build", "icon")
FINALS = os.path.join(BUILD, "finals")
DOCS = os.path.join(ROOT, "docs", "design", "icon-finals")
ICTOOL = "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
NS = 'xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"'
FONT = "Helvetica Neue"

CHOICES = [
    ("rosefull", "1. Rose Window", "Nick's pick from round 4, finished. The key wheel as stained glass, the hop at its heart."),
    ("rosestone", "2. Rose Window in stone", "The same window set in carved limestone. Warmer, more of a place."),
    ("gilded", "3. Gilded Sky", "Giotto's blue with gilded stars; the hop in gold leaf. Quieter, and the hop reads first."),
]

# Blank neighbours: muted fills in the spread a real Home Screen has.
TILES = ["#FFFFFF", "#34C759", "#0A84FF", "#FF9F0A", "#1C1C1E", "#FF375F", "#5E5CE6", "#64D2FF",
         "#30D158", "#FFD60A", "#AC8E68", "#8E8E93", "#BF5AF2", "#FF6961", "#E5E5EA", "#2C2C2E"]


def load_directions():
    spec = importlib.util.spec_from_file_location("directions", os.path.join(HERE, "directions.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run(args):
    result = subprocess.run(args, capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode()[:2000] or f"failed: {args[0]}")


def ictool(icon, out, platform, rendition, size):
    run([ICTOOL, icon, "--export-image", "--output-file", out, "--platform", platform,
         "--rendition", rendition, "--width", str(size), "--height", str(size), "--scale", "1"])


def renders(directions, key):
    icon = directions.write_icon(key)
    looks = {}
    for platform, rendition in [("iOS", "Default"), ("iOS", "Dark"), ("iOS", "TintedDark"), ("macOS", "Default")]:
        out = os.path.join(FINALS, f"{key}-{platform}-{rendition}.png")
        ictool(icon, out, platform, rendition, 1024)
        looks[(platform, rendition)] = out
    return looks


def home_screen(icon_path, dark, x0, y0, scale, seed):
    """An iPhone 17 Pro Home Screen (402 × 874 points) at `scale` pixels a point. Starhop is the second icon
    of the second row; every other tile is blank."""
    w, h = 402 * scale, 874 * scale
    top, bottom = ("#141A26", "#06080D") if dark else ("#E8E2D6", "#C9C1B2")
    label = "#FFFFFF" if dark else "#1C1C1E"
    gid = f"wall{seed}"
    defs = (f'<linearGradient id="{gid}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/>'
            f'<stop offset="1" stop-color="{bottom}"/></linearGradient>'
            f'<clipPath id="phone{seed}"><rect x="{x0}" y="{y0}" width="{w}" height="{h}" rx="{55 * scale}"/></clipPath>'
            f'<filter id="soft{seed}"><feGaussianBlur stdDeviation="{1.2 * scale}"/></filter>')
    body = f'<g clip-path="url(#phone{seed})"><rect x="{x0}" y="{y0}" width="{w}" height="{h}" fill="url(#{gid})"/>'
    size, left, pitch_x, pitch_y, first = 62, 28, 99, 102, 76
    radius = size * 0.2237
    tiles = itertools.cycle(TILES[seed * 5 % len(TILES):] + TILES[:seed * 5 % len(TILES)])
    for row in range(6):
        for col in range(4):
            x = x0 + (left + col * pitch_x) * scale
            y = y0 + (first + row * pitch_y) * scale
            if (row, col) == (1, 1):
                defs += f'<clipPath id="me{seed}"><rect x="{x}" y="{y}" width="{size * scale}" height="{size * scale}" rx="{radius * scale}"/></clipPath>'
                body += f'<image xlink:href="{icon_path}" x="{x}" y="{y}" width="{size * scale}" height="{size * scale}" clip-path="url(#me{seed})"/>'
                body += (f'<text x="{x + size * scale / 2}" y="{y + (size + 16) * scale}" font-family="{FONT}" '
                         f'font-size="{12 * scale}" font-weight="500" fill="{label}" text-anchor="middle">Starhop</text>')
            else:
                colour = next(tiles)
                body += (f'<g filter="url(#soft{seed})" opacity="0.92"><rect x="{x}" y="{y}" width="{size * scale}" '
                         f'height="{size * scale}" rx="{radius * scale}" fill="{colour}"/>'
                         f'<rect x="{x + 14 * scale}" y="{y + (size + 8) * scale}" width="{34 * scale}" height="{6 * scale}" '
                         f'rx="{3 * scale}" fill="{label}" opacity="0.35"/></g>')
    # The dock: a glass platter with four blank tiles.
    dy = y0 + (874 - 112) * scale
    body += (f'<rect x="{x0 + 14 * scale}" y="{dy}" width="{374 * scale}" height="{88 * scale}" rx="{36 * scale}" '
             f'fill="{"#FFFFFF" if dark else "#FFFFFF"}" opacity="{0.12 if dark else 0.35}"/>')
    for col in range(4):
        x = x0 + (left + col * pitch_x) * scale
        body += (f'<rect x="{x}" y="{dy + 13 * scale}" width="{size * scale}" height="{size * scale}" rx="{radius * scale}" '
                 f'fill="{TILES[(col * 3 + seed) % len(TILES)]}" opacity="0.9" filter="url(#soft{seed})"/>')
    # Status bar.
    body += (f'<text x="{x0 + 52 * scale}" y="{y0 + 34 * scale}" font-family="{FONT}" font-size="{17 * scale}" '
             f'font-weight="600" fill="{label}" text-anchor="middle">9:41</text></g>')
    body += (f'<rect x="{x0}" y="{y0}" width="{w}" height="{h}" rx="{55 * scale}" fill="none" '
             f'stroke="#3A3A3C" stroke-width="{4 * scale}"/>')
    return defs, body


def dock(icon_path, x0, y0, scale):
    """A Mac desktop's bottom edge with the Dock: nine blank tiles and Starhop, running, with its name up."""
    w, h = 980 * scale, 260 * scale
    defs = (f'<linearGradient id="desk" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2B3A55"/>'
            f'<stop offset="1" stop-color="#0F1420"/></linearGradient>'
            f'<clipPath id="deskclip"><rect x="{x0}" y="{y0}" width="{w}" height="{h}" rx="{18 * scale}"/></clipPath>'
            f'<filter id="dsoft"><feGaussianBlur stdDeviation="{0.8 * scale}"/></filter>')
    body = f'<g clip-path="url(#deskclip)"><rect x="{x0}" y="{y0}" width="{w}" height="{h}" fill="url(#desk)"/>'
    n, size, gap = 10, 64, 10
    dock_w = n * size + (n - 1) * gap + 24
    dx = x0 + (w - dock_w * scale) / 2
    dy = y0 + h - (size + 28) * scale
    body += (f'<rect x="{dx}" y="{dy}" width="{dock_w * scale}" height="{(size + 18) * scale}" rx="{22 * scale}" '
             f'fill="#FFFFFF" opacity="0.16"/><rect x="{dx}" y="{dy}" width="{dock_w * scale}" height="{(size + 18) * scale}" '
             f'rx="{22 * scale}" fill="none" stroke="#FFFFFF" stroke-opacity="0.28" stroke-width="{1 * scale}"/>')
    for i in range(n):
        x = dx + (12 + i * (size + gap)) * scale
        y = dy + 7 * scale
        if i == 4:
            # macOS draws the icon's own shape; the render already has it, so no mask.
            body += f'<image xlink:href="{icon_path}" x="{x}" y="{y}" width="{size * scale}" height="{size * scale}"/>'
            body += f'<circle cx="{x + size * scale / 2}" cy="{dy + (size + 13.5) * scale}" r="{2 * scale}" fill="#FFFFFF" opacity="0.8"/>'
            tip_w = 76
            tx = x + (size - tip_w) * scale / 2
            body += (f'<rect x="{tx}" y="{dy - 40 * scale}" width="{tip_w * scale}" height="{26 * scale}" rx="{7 * scale}" '
                     f'fill="#2C2C2E" opacity="0.92"/><text x="{tx + tip_w * scale / 2}" y="{dy - 22 * scale}" '
                     f'font-family="{FONT}" font-size="{13 * scale}" fill="#FFFFFF" text-anchor="middle">Starhop</text>')
        else:
            inset = 6
            body += (f'<rect x="{x + inset * scale}" y="{y + inset * scale}" width="{(size - 2 * inset) * scale}" '
                     f'height="{(size - 2 * inset) * scale}" rx="{12 * scale}" fill="{TILES[(i * 5 + 2) % len(TILES)]}" '
                     f'opacity="0.9" filter="url(#dsoft)"/>')
    body += "</g>"
    return defs, body


def compose(key, title, note, looks):
    scale = 2
    width, height = 2160, 2700
    defs, body = "", f'<rect width="{width}" height="{height}" fill="#0B0B0D"/>'
    body += f'<text x="80" y="120" font-family="{FONT}" font-size="64" font-weight="700" fill="#FFFFFF">{title}</text>'
    body += f'<text x="80" y="180" font-family="{FONT}" font-size="32" fill="#A5ABB8">{note}</text>'
    d, b = home_screen(looks[("iOS", "Dark")], True, 80, 240, scale, 1)
    defs += d; body += b
    d, b = home_screen(looks[("iOS", "Default")], False, 80 + 402 * scale + 120, 240, scale, 2)
    defs += d; body += b
    d, b = dock(looks[("macOS", "Default")], 120, 240 + 874 * scale + 60, 1.96)
    defs += d; body += b
    svg_path = os.path.join(FINALS, f"{key}-sheet.svg")
    with open(svg_path, "w") as f:
        f.write(f'<svg {NS} width="{width}" height="{height}" viewBox="0 0 {width} {height}"><defs>{defs}</defs>{body}</svg>')
    out = os.path.join(DOCS, f"{key}.png")
    run(["rsvg-convert", "-o", out, svg_path])
    return out


def small(looks_by_key):
    """All three at Settings (29pt), Spotlight (40pt) and Home Screen (64pt) sizes, at 2x, dark and light."""
    sizes = [58, 80, 128]
    width, height = 1100, 620
    defs, body = "", f'<rect width="{width}" height="{height}" fill="#0B0B0D"/><rect y="{height / 2}" width="{width}" height="{height / 2}" fill="#E8E2D6"/>'
    for i, (key, title, _) in enumerate(CHOICES):
        x = 60 + i * 350
        for half, rendition in enumerate(("Dark", "Default")):
            y0 = 60 + half * height / 2
            xx = x
            for j, s in enumerate(sizes):
                cid = f"c{i}{half}{j}"
                defs += f'<clipPath id="{cid}"><rect x="{xx}" y="{y0 + 128 - s}" width="{s}" height="{s}" rx="{s * 0.2237}"/></clipPath>'
                body += f'<image xlink:href="{looks_by_key[key][("iOS", rendition)]}" x="{xx}" y="{y0 + 128 - s}" width="{s}" height="{s}" clip-path="url(#{cid})"/>'
                xx += s + 24
            colour = "#FFFFFF" if half == 0 else "#1C1C1E"
            body += f'<text x="{x}" y="{y0 + 180}" font-family="{FONT}" font-size="26" font-weight="600" fill="{colour}">{title}</text>'
    svg_path = os.path.join(FINALS, "small.svg")
    with open(svg_path, "w") as f:
        f.write(f'<svg {NS} width="{width}" height="{height}" viewBox="0 0 {width} {height}"><defs>{defs}</defs>{body}</svg>')
    run(["rsvg-convert", "-o", os.path.join(DOCS, "small.png"), svg_path])


def main():
    directions = load_directions()
    os.makedirs(FINALS, exist_ok=True)
    os.makedirs(DOCS, exist_ok=True)
    run([sys.executable, "-I", os.path.join(HERE, "directions.py")] + [key for key, _, _ in CHOICES])
    looks_by_key = {}
    for key, title, note in CHOICES:
        looks_by_key[key] = renders(directions, key)
        print("wrote", compose(key, title, note, looks_by_key[key]))
    small(looks_by_key)
    print("wrote", os.path.join(DOCS, "small.png"))


if __name__ == "__main__":
    main()
