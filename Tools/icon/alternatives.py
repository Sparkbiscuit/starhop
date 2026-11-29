#!/usr/bin/env python3
"""Icon alternatives for Nick's pick at the cut (docs/design/icon.md, "Alternatives, 2026-11-28 night").

    Tools/promo/run.sh icon && python3 -I Tools/icon/alternatives.py

Nick reads the shipping Rose Window as "almost a religious symbol". The alternatives keep the icon's identity
(the key colours, a hop, the night) and lose the window, the radial panes and the haloed centre. Their layers are
drawn by the promo kit (Tools/promo/icon.swift) with the app's own nebula and stars; this script writes each as an
.icon under build/icon/, renders it with Xcode's ictool, and composes:

- docs/design/icon-alternatives/sizes.png: all four at the 1024 and at 64, 40 and 29pt, on dark and light.
- docs/design/icon-alternatives/<key>.png: each on an iPhone Home Screen (dark and light) and in the Mac's Dock.

Reuses finals.py's renderer and mockups. Needs rsvg-convert and Xcode.
"""
import importlib.util
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DOCS = os.path.join(ROOT, "docs", "design", "icon-alternatives")

CHOICES = [
    ("rosefull", "Now: Rose Window", "The shipping icon. The key wheel as stained glass, the hop at its heart."),
    ("alt-three", "A. Three Stars", "The mark's two hops, key colours to gold, on the nebula."),
    ("alt-one", "B. One Hop", "A key star to the gold, close, on the nebula."),
]


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, f"{name}.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def sizes_sheet(finals, looks_by_key):
    """Each icon in a row: the 1024 large, then Home Screen and App Store search (64pt), Spotlight (40pt) and
    Settings (29pt), at 2x, on a dark wallpaper and a light one."""
    big, px = 300, [128, 80, 58]
    row_h = big + 90
    width, height = 1840, 120 + row_h * len(CHOICES)
    font = finals.FONT
    defs = ""
    body = (f'<rect width="{width}" height="{height}" fill="#0B0B0D"/>'
            f'<rect x="{80 + big + 60}" y="80" width="{(width - (80 + big + 60) - 40) / 2}" height="{height - 100}" rx="24" fill="#141A26"/>'
            f'<rect x="{80 + big + 60 + (width - (80 + big + 60) - 40) / 2 + 20}" y="80" width="{(width - (80 + big + 60) - 40) / 2 - 20}" height="{height - 100}" rx="24" fill="#E8E2D6"/>'
            f'<text x="80" y="56" font-family="{font}" font-size="36" font-weight="700" fill="#FFFFFF">The icon: now, and two alternatives</text>')
    half_w = (width - (80 + big + 60) - 40) / 2
    for i, (key, title, _) in enumerate(CHOICES):
        y = 110 + i * row_h
        cid = f"big{i}"
        defs += f'<clipPath id="{cid}"><rect x="80" y="{y}" width="{big}" height="{big}" rx="{big * 0.2237}"/></clipPath>'
        body += f'<image href="{looks_by_key[key][("iOS", "Default")]}" x="80" y="{y}" width="{big}" height="{big}" clip-path="url(#{cid})"/>'
        body += f'<text x="80" y="{y + big + 44}" font-family="{font}" font-size="28" font-weight="600" fill="#FFFFFF">{title}</text>'
        for half, rendition in enumerate(("Dark", "Default")):
            x = 80 + big + 60 + half * (half_w + 20) + 50
            for j, s in enumerate(px):
                cid = f"c{i}{half}{j}"
                top = y + (big - 128) / 2 + (128 - s)
                defs += f'<clipPath id="{cid}"><rect x="{x}" y="{top}" width="{s}" height="{s}" rx="{s * 0.2237}"/></clipPath>'
                body += f'<image href="{looks_by_key[key][("iOS", rendition)]}" x="{x}" y="{top}" width="{s}" height="{s}" clip-path="url(#{cid})"/>'
                if i == 0:
                    colour = "#A5ABB8" if half == 0 else "#5A5A5E"
                    body += (f'<text x="{x + s / 2}" y="{y - 4}" font-family="{font}" font-size="20" fill="{colour}" '
                             f'text-anchor="middle">{["64pt", "40pt", "29pt"][j]}</text>')
                x += s + 60
    svg_path = os.path.join(finals.FINALS, "alt-sizes.svg")
    with open(svg_path, "w") as f:
        f.write(f'<svg {finals.NS} width="{width}" height="{height}" viewBox="0 0 {width} {height}"><defs>{defs}</defs>{body}</svg>')
    out = os.path.join(DOCS, "sizes.png")
    finals.run(["rsvg-convert", "-o", out, svg_path])
    return out


def main():
    finals = load("finals")
    directions = load("directions")
    os.makedirs(finals.FINALS, exist_ok=True)
    os.makedirs(DOCS, exist_ok=True)
    finals.DOCS = DOCS
    subprocess.run([sys.executable, "-I", os.path.join(HERE, "directions.py"), "rosefull"], check=True, capture_output=True)
    for key, _, _ in CHOICES[1:]:
        for layer in ("background", "middle", "front"):
            if not os.path.exists(os.path.join(directions.OUT, f"{key}-{layer}.png")):
                sys.exit(f"missing build/icon/{key}-{layer}.png: run Tools/promo/run.sh icon first")
    looks_by_key = {}
    for key, title, note in CHOICES:
        looks_by_key[key] = finals.renders(directions, key)
        if key != "rosefull":
            print("wrote", finals.compose(key, title, note, looks_by_key[key]))
    print("wrote", sizes_sheet(finals, looks_by_key))


if __name__ == "__main__":
    main()
