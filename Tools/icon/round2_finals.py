#!/usr/bin/env python3
"""Icon round 2's three finals, as real Icon Composer documents (docs/design/icon.md, "Round 2").

    python3 -I Tools/icon/round2_finals.py variants      # every variant, iOS Default at 512, side by side
    python3 -I Tools/icon/round2_finals.py [key ...]     # the finals: .icon documents and every look

Each final is drawn as the layers Liquid Glass works with (a fill, then groups from the front back), written as
build/icon/round2/<key>.icon and rendered by Xcode's own Icon Composer renderer (ictool), in the iOS looks and on
the Mac. The material is Apple's glass itself: every coloured shape is its own pane, lit and shadowed by the
system, on a flat night fill. No noise, no glow and no painted highlight.

The grid is a 64 px module on Apple's 1024 canvas (16 units). Every corner that could meet the system's mask
stays at least 1.25 units inside it, measured against the squircle's corner (radius 0.2237 of the side).

Needs rsvg-convert and Xcode.
"""
import json
import math
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import round2 as r2  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "build", "icon", "round2")
ICTOOL = "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
S, U = 1024, 64
NIGHT = r2.NIGHT
LOOKS = [("iOS", "Default"), ("iOS", "Dark"), ("iOS", "TintedDark"), ("iOS", "ClearDark"), ("macOS", "Default")]


def layer(body, defs=""):
    return f'<svg {r2.NS} width="{S}" height="{S}" viewBox="0 0 {S} {S}"><defs>{defs}</defs>{body}</svg>'


def group(name, body, glass=True, shadow=True):
    return {"name": name, "svg": layer(body), "glass": glass, "shadow": shadow}


def rect(x, y, side, fill):
    return f'<rect x="{x:.1f}" y="{y:.1f}" width="{side:.1f}" height="{side:.1f}" fill="{fill}"/>'


# A. Interaction of Keys ---------------------------------------------------------------------------------------
# Albers' Homage to the Square (1950-76): nested squares that sit low, so each one sinks into the next. Ours
# rise, and step toward the upper right, a hop at each step: of the margin each square leaves, five parts go
# left and three right, one part above and three below (Albers' vertical, turned over). Albers ran the Bauhaus
# glass workshop before he painted the squares; here each square is a pane of glass on the one behind it.

ALBERS_LAYOUTS = {
    # (side of the first square, its x, its y, the margin each later step leaves), in grid units.
    "step": (10, 3.5, 1.75, 3, (5 / 8, 1 / 4)),
    "rise": (10, 3, 1.5, 3, (1 / 2, 1 / 4)),
}
ALBERS_PALETTES = {
    "walk": (r2.mix(NIGHT, r2.KEY_DEEP[9], 0.55), r2.KEY_DEEP[9], r2.KEY_A[10], r2.GOLD),
    "keys": (NIGHT, r2.KEY_A[9], r2.KEY_A[10], r2.GOLD),
    "dusk": (r2.mix(NIGHT, r2.KEY_DEEP[10], 0.42), r2.mix(r2.KEY_DEEP[9], r2.KEY_A[9], 0.25), r2.KEY_A[10], r2.GOLD),
}


def albers(layout="step", palette="dusk"):
    side, x, y, step, (fx, fy) = ALBERS_LAYOUTS[layout]
    tile, c1, c2, c3 = ALBERS_PALETTES[palette]
    squares = [(x * U, y * U, side * U)]
    for _ in range(2):
        px, py, ps = squares[-1]
        squares.append((px + step * fx * U, py + step * fy * U, ps - step * U))
    groups = [group(name, rect(*sq, colour)) for name, sq, colour in
              zip(("Gold", "Blue", "Violet"), squares[::-1], (c3, c2, c1))]
    return tile, groups


def albers_two(split="diagonal"):
    """Interaction of Color's lesson that one colour can look like two: a gold pane across the line between two
    keys, deep on one side and light on the other, so one gold reads as two. The mix from one song to the next."""
    deep, light = r2.mix(NIGHT, r2.KEY_DEEP[9], 0.8), r2.KEY_B[10]
    if split == "diagonal":
        field = f'<polygon points="{-U},{-U} {S + U},{-U} {S + U},{S + U}" fill="{light}"/>'
    else:
        field = f'<rect x="{8 * U}" y="{-U}" width="{S}" height="{S + 2 * U}" fill="{light}"/>'
    side = 6 * U
    gold = rect(8 * U - side / 2, 8 * U - side / 2, side, r2.GOLD)
    return deep, [group("Gold", gold), group("Next", field)]


# B. Line Change ----------------------------------------------------------------------------------------------
# Beck's Underground diagram (1933): lines run flat, upright or at 45 degrees, at one width with one bend radius;
# a station is a tick and a change of line is a ring. Ours: a set is a route, a song is a station, and a change
# of key is a change of line, at a gold interchange. The lines are panes of glass, like the vitreous enamel of
# the Underground's own signs.

def line_change(out_key=10, ticks_on=False, network_x=None):
    w, R = 2 * U, 2 * U
    y_in, y_out = 11 * U, 5 * U
    rise = y_in - y_out
    xa = 8 * U - rise / 2
    xb = xa + rise
    t = R * math.tan(math.pi / 8)
    d = math.sqrt(0.5)
    cx, cy = (xa + xb) / 2, (y_in + y_out) / 2
    a, b = r2.KEY_A[9], r2.KEY_A[out_key]
    first = (f'M {-U} {y_in} L {xa - t:.1f} {y_in} A {R} {R} 0 0 0 {xa + t * d:.1f} {y_in - t * d:.1f} '
             f'L {cx:.1f} {cy:.1f}')
    second = (f'M {cx:.1f} {cy:.1f} L {xb - t * d:.1f} {y_out + t * d:.1f} A {R} {R} 0 0 1 {xb + t:.1f} {y_out} '
              f'L {S + U} {y_out}')
    tw, tl = 0.42 * U, 0.62 * U
    ticks = "" if not ticks_on else "".join(f'<rect x="{x - tw / 2:.1f}" y="{y_in - w / 2 - tl + 1:.1f}" width="{tw:.1f}" height="{tl:.1f}" '
                    f'fill="{a}"/>' for x in (1.75 * U, 3.25 * U))
    ticks += "" if not ticks_on else "".join(f'<rect x="{x - tw / 2:.1f}" y="{y_out + w / 2 - 1:.1f}" width="{tw:.1f}" height="{tl:.1f}" '
                     f'fill="{b}"/>' for x in (12.75 * U, 14.25 * U))
    route = (f'<path d="{first}" fill="none" stroke="{a}" stroke-width="{w}"/>'
             f'<path d="{second}" fill="none" stroke="{b}" stroke-width="{w}"/>{ticks}')
    ring = (f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{1.6 * U:.1f}" fill="{NIGHT}" stroke="{r2.GOLD}" '
            f'stroke-width="{0.75 * U:.1f}"/>')
    groups = [group("Interchange", ring), group("Route", route)]
    if network_x is not None:
        nx = network_x * U
        network = (f'<path d="M {nx:.1f} {-U} L {nx:.1f} {S + U}" stroke="{r2.mix(NIGHT, r2.KEY_DEEP[2], 0.6)}" '
                   f'stroke-width="{w}" fill="none"/>')
        groups.append(group("Network", network, glass=False, shadow=False))
    return NIGHT, groups


# C. Tonnetz -------------------------------------------------------------------------------------------------
# Euler's lattice of harmony (1739): every triangle is a chord, and its neighbour across an edge keeps two of its
# three notes. A strip of them, minor and major in turn, walks the circle of fifths (A minor, C, E minor, G...),
# which is the key wheel's walk from A to B and on to the next number. Ours: that walk as panes of glass in the
# key colours, A deep and B light in turn, up to the gold, on Euler's lattice etched behind.

def tonnetz(bleed=True):
    s = 4.25 * U if bleed else S / 3.3
    h = s * math.sqrt(3) / 2

    def P(j, r):
        return (j * s + r * s / 2, r * h)

    def up(j, r):
        return [P(j, r), P(j - 1, r + 1), P(j, r + 1)]

    def down(j, r):
        return [P(j, r), P(j + 1, r), P(j, r + 1)]

    rows = 4 if bleed else 3
    run = []
    for k in range(rows):
        run += [up(k, rows - k), down(k, rows - k)]
    keys = ([(8, "A"), (8, "B"), (9, "A"), (9, "B"), (10, "A"), (10, "B"), (11, "A")] if bleed else
            [(9, "A"), (9, "B"), (10, "A"), (10, "B"), (11, "A")])

    def centroid(t):
        return sum(p[0] for p in t) / 3, sum(p[1] for p in t) / 3

    if bleed:
        gx, gy = centroid(run[-1])
        ox, oy = 0.635 * S - gx, 0.265 * S - gy
    else:
        xs = [p[0] for t in run for p in t]
        ys = [p[1] for t in run for p in t]
        ox, oy = S / 2 - (min(xs) + max(xs)) / 2, S / 2 - (min(ys) + max(ys)) / 2

    gap = 0.25 * U
    r_in = s / (2 * math.sqrt(3))
    k_in = (r_in - gap / 2) / r_in

    def pane(t, fill):
        cx, cy = centroid(t)
        pts = " ".join(f"{cx + (x - cx) * k_in + ox:.1f},{cy + (y - cy) * k_in + oy:.1f}" for x, y in t)
        return f'<polygon points="{pts}" fill="{fill}"/>'

    lines = ""
    for r in range(-6, 12):
        y = r * h + oy
        lines += f'<line x1="{-U}" y1="{y:.1f}" x2="{S + U}" y2="{y:.1f}"/>'
    for j in range(-8, 12):
        x0 = j * s + ox
        for sign in (1, -1):
            # Through P(j, 0) along the lattice's two slanted directions, far past the tile.
            y1, y2 = -2 * S, 3 * S
            lines += (f'<line x1="{x0 + sign * (y1 - oy) / math.sqrt(3):.1f}" y1="{y1}" '
                      f'x2="{x0 + sign * (y2 - oy) / math.sqrt(3):.1f}" y2="{y2}"/>')
    lattice = f'<g stroke="{r2.mix(NIGHT, r2.KEY_DEEP[10], 0.42)}" stroke-width="{0.09 * U:.1f}">{lines}</g>'
    colour = {"A": r2.KEY_A, "B": r2.KEY_B}
    walk = "".join(pane(t, colour[ring][n]) for t, (n, ring) in zip(run[:-1], keys))
    gold = pane(run[-1], r2.GOLD)
    return NIGHT, [group("Now", gold), group("Walk", walk), group("Lattice", lattice, glass=False, shadow=False)]


VARIANTS = [
    ("albers-step-dusk", lambda: albers("step", "dusk")),
    ("albers-two-diagonal", lambda: albers_two("diagonal")),
    ("albers-two-vertical", lambda: albers_two("vertical")),
    ("tonnetz-bleed", lambda: tonnetz(True)),
    ("line-clean-10", lambda: line_change(10)),
    ("line-net-10", lambda: line_change(10, network_x=12.5)),
    ("line-clean-11", lambda: line_change(11)),
    ("line-net-11", lambda: line_change(11, network_x=12.5)),
]

FINALS = [
    ("albers", "A. Interaction of Keys", lambda: albers("step", "dusk")),
    ("line", "B. Line Change", lambda: line_change(10)),
    ("tonnetz", "C. Tonnetz", lambda: tonnetz(True)),
]


def srgb(hex_colour):
    return "srgb:" + ",".join(f"{int(hex_colour[i:i + 2], 16) / 255:.5f}" for i in (1, 3, 5)) + ",1.00000"


def write_icon(key, fill, groups):
    """build/icon/round2/<key>.icon from the groups, front first."""
    root = os.path.join(OUT, f"{key}.icon")
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(os.path.join(root, "Assets"))
    entries = []
    for g in groups:
        image = f'{g["name"].lower()}.png'
        png = os.path.join(OUT, "layers", f"{key}-{image}")
        r2.render(g["svg"], png)
        shutil.copy(png, os.path.join(root, "Assets", image))
        entries.append({"layers": [{"glass": g["glass"], "image-name": image, "name": g["name"]}],
                        "shadow": {"kind": "neutral" if g["shadow"] else "none", "opacity": 0.5 if g["shadow"] else 0},
                        "translucency": {"enabled": False, "value": 0}})
    icon = {"fill": {"solid": srgb(fill)}, "groups": entries, "supported-platforms": {"squares": "shared"}}
    with open(os.path.join(root, "icon.json"), "w") as f:
        json.dump(icon, f, indent=2, sort_keys=True)
        f.write("\n")
    return root


def export(icon, png, platform="iOS", rendition="Default", size=1024):
    os.makedirs(os.path.dirname(png), exist_ok=True)
    subprocess.run([ICTOOL, icon, "--export-image", "--output-file", png, "--platform", platform, "--rendition",
                    rendition, "--width", str(size), "--height", str(size), "--scale", "1"], check=True,
                   capture_output=True)
    return png


def looks(key, icon, size=1024):
    return {(p, r): export(icon, os.path.join(OUT, "looks", f"{key}-{p}-{r}.png"), p, r, size) for p, r in LOOKS}


def variants():
    pngs = []
    for key, make in VARIANTS:
        fill, groups = make()
        icon = write_icon(f"v-{key}", fill, groups)
        pngs.append(export(icon, os.path.join(OUT, "variants", f"{key}.png"), size=512))
        print("rendered", key)
    cells = "".join(f'<image xlink:href="{p}" x="{20 + (i % 4) * 532}" y="{20 + (i // 4) * 572}" width="512" '
                    f'height="512"/><text x="{20 + (i % 4) * 532}" y="{20 + (i // 4) * 572 + 546}" fill="#FFF" '
                    f'font-family="Helvetica Neue" font-size="22">{k}</text>' for i, (p, (k, _)) in
                    enumerate(zip(pngs, VARIANTS)))
    w, h = 20 + 4 * 532, 20 + 2 * 572
    src = os.path.join(OUT, "variants", "sheet.svg")
    with open(src, "w") as f:
        f.write(f'<svg {r2.NS} width="{w}" height="{h}"><rect width="{w}" height="{h}" fill="#1C1F26"/>{cells}</svg>')
    subprocess.run(["rsvg-convert", "-o", src[:-4] + ".png", src], check=True)
    print("wrote", src[:-4] + ".png")


def main():
    args = sys.argv[1:]
    if args == ["variants"]:
        variants()
        return
    for key, title, make in FINALS:
        if args and key not in args:
            continue
        fill, groups = make()
        looks(key, write_icon(key, fill, groups))
        print("rendered", key)


if __name__ == "__main__":
    main()
