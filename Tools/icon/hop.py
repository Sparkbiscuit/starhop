#!/usr/bin/env python3
"""Draws the hop, the heart of Starhop's icon, for use inside the app (docs/design/desk/2026-11-17-whole-app.md, 1 and 2).

    python3 -I Tools/icon/hop.py

Writes, next to this script:
- hop.svg: the mark in colour (first launch, the about screen): three eight-point gold-glass stars on a painted
  gold line, the icon's exact geometry, on transparency. Replaces StarhopMark's four-point sparkles.
- hop-glyph.svg: the same as a one-colour template, for an asset catalog image set rendered as a template
  (preserve vector data), where the app uses `sparkles` today. The line tucks under each star through a
  knocked-out gap, so it reads in one colour.
- hop-unlit.svg: the outline the empty states use: the stars as strokes, no fill, and the line dashed.

and renders each at the sizes the app draws them into build/icon/hop/, to check before installing.
The geometry is the icon's (directions.py, rose_window_layers "hop"): stars at (436, 588, 38), (498, 516, 46)
and (568, 452, 54) in the 1024 icon, joined by two quadratic curves. Each star has four long arms (1.0), four
diagonal arms (0.71) and waists at 0.44 of its radius.
"""
import math
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "build", "icon", "hop")

# The icon's hop, moved so its box starts at the origin with a small margin.
STARS = ((436, 588, 38), (498, 516, 46), (568, 452, 54))
MIN_X, MIN_Y = 398 - 6, 398 - 6
SIZE = 240  # the view box: 224 by 228 of art, centred


def f1(v):
    return f"{v:.1f}".rstrip("0").rstrip(".")


def moved(scale=1.0):
    # scale shrinks the stars, not the spacing, so the line between them has room to read.
    return [(x - MIN_X + 2, y - MIN_Y, r * scale) for x, y, r in STARS]


def star(cx, cy, r, diagonal=0.71, waist=0.44):
    pts = []
    for k in range(16):
        rr = r if k % 4 == 0 else (r * diagonal if k % 4 == 2 else r * waist)
        a = math.radians(k * 22.5 - 90)
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return "M " + " L ".join(f"{f1(x)} {f1(y)}" for x, y in pts) + " Z"


def line():
    (ax, ay, _), (bx, by, _), (ex, ey, _) = moved()
    return f"M {f1(ax)} {f1(ay)} Q {f1(ax + 10)} {f1(ay - 52)} {f1(bx)} {f1(by)} Q {f1(bx + 22)} {f1(by - 52)} {f1(ex)} {f1(ey)}"


def doc(body, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {SIZE} {SIZE}" width="{SIZE}" height="{SIZE}">'
            f"<defs>{defs}</defs>{body}</svg>\n")


def colour():
    defs = (
        '<radialGradient id="stain" cx="0.42" cy="0.4" r="0.62"><stop offset="0" stop-color="#FFF0BE"/>'
        '<stop offset="0.45" stop-color="#F6BE45"/><stop offset="1" stop-color="#C47A10"/></radialGradient>'
        '<linearGradient id="paint" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="#C98A1E"/>'
        '<stop offset="1" stop-color="#F7B83D"/></linearGradient>'
    )
    stars = moved(0.82)
    # The line is painted on the glass, so it runs under the stars; each star keeps a hairline of night
    # around it where the line meets it, the way lead separates the pieces in the icon.
    body = (
        f'<path d="{line()}" fill="none" stroke="url(#paint)" stroke-width="9" stroke-linecap="round"/>'
        + "".join(f'<path d="{star(x, y, r)}" fill="none" stroke="#060911" stroke-width="7" stroke-linejoin="round"/>'
                  for x, y, r in stars)
        + "".join(f'<path d="{star(x, y, r)}" fill="url(#stain)"/>' for x, y, r in stars)
    )
    return doc(body, defs)


def glyph():
    # One colour. The stars are smaller and plumper (diagonals 0.6, waists 0.4) and the line heavier, so it
    # holds at 17pt as a rising stroke, not three loose stars; the gap around each star is cut from the line.
    stars = moved(0.74)
    mask = (
        f'<mask id="gap" maskUnits="userSpaceOnUse" x="0" y="0" width="{SIZE}" height="{SIZE}">'
        f'<rect width="{SIZE}" height="{SIZE}" fill="#fff"/>'
        + "".join(f'<path d="{star(x, y, r, 0.6, 0.4)}" fill="#000" stroke="#000" stroke-width="9" stroke-linejoin="round"/>'
                  for x, y, r in stars)
        + "</mask>"
    )
    body = (
        f'<path d="{line()}" fill="none" stroke="#000" stroke-width="14" stroke-linecap="round" mask="url(#gap)"/>'
        + "".join(f'<path d="{star(x, y, r, 0.6, 0.4)}" fill="#000"/>' for x, y, r in stars)
    )
    return doc(body, mask)


def unlit():
    stars = moved(0.82)
    body = (
        f'<path d="{line()}" fill="none" stroke="#6F7581" stroke-width="7" stroke-linecap="round" stroke-dasharray="0.1 14"/>'
        + "".join(f'<path d="{star(x, y, r)}" fill="#060911" stroke="#6F7581" stroke-width="6" stroke-linejoin="round"/>'
                  for x, y, r in stars)
    )
    return doc(body)


def render(svg_path, png_path, px, background=None):
    args = ["rsvg-convert", "-w", str(px), "-h", str(px)]
    if background:
        args += ["-b", background]
    subprocess.run(args + ["-o", png_path, svg_path], check=True)


def main():
    if shutil.which("rsvg-convert") is None:
        sys.exit("rsvg-convert not found: brew install librsvg")
    os.makedirs(OUT, exist_ok=True)
    files = {"hop.svg": colour(), "hop-glyph.svg": glyph(), "hop-unlit.svg": unlit()}
    for name, text in files.items():
        with open(os.path.join(HERE, name), "w") as f:
            f.write(text)
    # The sizes the app draws them: the mark at 120pt (first launch) on night; the glyph at 17, 22 and 28pt
    # (rows, toolbar, tab bar) at 3x, on night as ink; the unlit outline at 56pt.
    render(os.path.join(HERE, "hop.svg"), os.path.join(OUT, "mark-120@3x.png"), 360, "#060911")
    for pt in (17, 22, 28):
        render(os.path.join(HERE, "hop-glyph.svg"), os.path.join(OUT, f"glyph-{pt}@3x.png"), pt * 3, "#E8ECF4")
    render(os.path.join(HERE, "hop-unlit.svg"), os.path.join(OUT, "unlit-56@3x.png"), 168, "#060911")
    print(f"wrote {', '.join(files)} in {os.path.relpath(HERE, ROOT)}; renders in {os.path.relpath(OUT, ROOT)}")


if __name__ == "__main__":
    main()
