"""The hop as a small glyph (tab bar, sidebar, buttons, 24pt): hop-glyph.svg's design tuned for size.

At 20pt the full mark's stars are specks and its masked line reads as a wand, so here the stars are bigger
and fatter at the waist, spread further apart, and the line is a plain stroke trimmed short of each star
(no mask: the asset catalog's SVG renderer is safest with plain paths). One colour; the app tints it.

A straight diagonal from star to star still read as a magic wand at sidebar size (the art director's gate,
2026-11-17), and a wand is the other "AI" glyph. So the stars rise gently and the line jumps between them in
two high arcs: you see the hop, a thing moving from star to star, not a stick with a star on the end.

    python3 -I Tools/icon/hop-small.py > App/Resources/Assets.xcassets/Hop.imageset/hop.svg
"""
import math

BOX = 240
STARS = [(32, 164, 30), (117, 128, 34), (200, 84, 38)]  # centre x, y, radius: a gentle rise
CONTROLS = [(70, 60), (156, 16)]                         # each arc's control: high, so each is a hop
RATIOS = [1.0, 0.48, 0.74, 0.48]                          # long arm, waist, diagonal, waist
LINE = 16                                                 # stroke width in box units
GAP = 6                                                   # air between the line's end and a star


def star_path(cx, cy, r):
    points = []
    for i in range(16):
        a = i * math.pi / 8 - math.pi / 2
        rr = r * RATIOS[i % 4]
        points.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return "M " + " L ".join(f"{x:.1f} {y:.1f}" for x, y in points) + " Z"


def quad(p0, p1, p2, t):
    u = 1 - t
    return (u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0], u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1])


def arc(a, b, control):
    """The quadratic from star a to star b, kept only where it's clear of both stars' bodies."""
    keep = []
    for i in range(201):
        p = quad(a[:2], control, b[:2], i / 200)
        clear = all(math.dist(p, s[:2]) > s[2] * 0.5 + GAP + LINE / 2 for s in (a, b))
        if clear:
            keep.append(p)
    return "M " + " L ".join(f"{x:.1f} {y:.1f}" for x, y in keep) if len(keep) > 1 else ""


paths = [arc(STARS[0], STARS[1], CONTROLS[0]), arc(STARS[1], STARS[2], CONTROLS[1])]
print(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {BOX} {BOX}" width="27.6" height="27.6">')
for d in paths:
    if d:
        print(f'<path d="{d}" fill="none" stroke="#000" stroke-width="{LINE}" stroke-linecap="round" stroke-linejoin="round"/>')
for s in STARS:
    print(f'<path d="{star_path(*s)}" fill="#000"/>')
print("</svg>")
