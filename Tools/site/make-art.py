#!/usr/bin/env python3
"""Draws the website's stand-in pictures: a night sky of key-coloured stars from the demo library.

    python3 -I Tools/site/make-art.py

These are STAND-INS. The real pictures are the store render pipeline's frames (docs/design/site.md,
Pictures); until Tools/storeshots delivers them, this draws the Star Map idea (songs as stars, saved
transitions as lines, a gold route) from Tools/storeshots/demo/make_demo.py's fictional library. It is not the
app's renderer and shows no app chrome and no words. Drop the real frames into site/img/ under the same
names and the pages pick them up.

Writes site/img/<name>.webp (full size), <name>@1x.webp (half size) and <name>.png (half size, the fallback),
and site/img/sky-*.  Needs rsvg-convert and cwebp (brew install librsvg webp). Everything is deterministic.
"""
import importlib.util
import math
import os
import random
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "site", "img")
DEMO = os.path.join(ROOT, "Tools", "storeshots", "demo", "make_demo.py")

NIGHT = "#060911"
GOLD = "#F7B83D"
INK = "#E8ECF4"


def load_demo():
    spec = importlib.util.spec_from_file_location("make_demo", DEMO)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# ---- colour: the app's key colours (docs/design/site.md, Tokens) -------------------------------------------


def oklch_to_hex(lightness, chroma, hue_degrees):
    h = math.radians(hue_degrees)
    a, b = chroma * math.cos(h), chroma * math.sin(h)
    l_ = lightness + 0.3963377774 * a + 0.2158037573 * b
    m_ = lightness - 0.1055613458 * a - 0.0638541728 * b
    s_ = lightness - 0.0894841775 * a - 1.2914855480 * b
    l3, m3, s3 = l_ ** 3, m_ ** 3, s_ ** 3
    rgb = (
        4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3,
        -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3,
        -0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3,
    )

    def encode(v):
        v = min(1.0, max(0.0, v))
        return 12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055

    return "#" + "".join(f"{round(encode(v) * 255):02X}" for v in rgb)


def key_color(camelot):
    number, letter = int(camelot[:-1]), camelot[-1]
    hue = (175 - (number - 1) * 30) % 360
    return oklch_to_hex(0.74, 0.15, hue) if letter == "A" else oklch_to_hex(0.85, 0.115, hue)


# ---- the library as a graph --------------------------------------------------------------------------------


def graph(demo):
    slugs = [row[0] for row in demo.SONGS]
    index = {slug: i for i, slug in enumerate(slugs)}
    edges = [(index[a], index[b], status) for a, b, status, *_ in demo.LINKS]
    return slugs, index, edges


def layout(count, edges, seed=11, iterations=500):
    """A plain spring layout in the unit square: the stand-in's own, not the app's."""
    rng = random.Random(seed)
    pos = [[rng.random(), rng.random()] for _ in range(count)]
    k = 0.9 / math.sqrt(count)
    temperature = 0.18
    for step in range(iterations):
        disp = [[0.0, 0.0] for _ in range(count)]
        for i in range(count):
            for j in range(i + 1, count):
                dx, dy = pos[i][0] - pos[j][0], pos[i][1] - pos[j][1]
                d = math.hypot(dx, dy) or 1e-4
                f = k * k / d
                disp[i][0] += dx / d * f
                disp[i][1] += dy / d * f
                disp[j][0] -= dx / d * f
                disp[j][1] -= dy / d * f
        for a, b, _ in edges:
            dx, dy = pos[a][0] - pos[b][0], pos[a][1] - pos[b][1]
            d = math.hypot(dx, dy) or 1e-4
            f = d * d / k
            disp[a][0] -= dx / d * f
            disp[a][1] -= dy / d * f
            disp[b][0] += dx / d * f
            disp[b][1] += dy / d * f
        for i in range(count):
            d = math.hypot(*disp[i]) or 1e-4
            move = min(d, temperature)
            pos[i][0] += disp[i][0] / d * move
            pos[i][1] += disp[i][1] / d * move
        temperature *= 0.992
    xs, ys = [p[0] for p in pos], [p[1] for p in pos]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    # y runs 0 to 1 and x 0 to the chart's own aspect, so a box can stretch it or fit it without bending it.
    return [((p[0] - x0) / (y1 - y0), (p[1] - y0) / (y1 - y0)) for p in pos]


# ---- drawing -----------------------------------------------------------------------------------------------


def star8(cx, cy, r):
    """The icon's eight-point star: long arms, a fat waist (never the four-point sparkle)."""
    ratios = [1.0, 0.48, 0.74, 0.48]
    pts = []
    for i in range(16):
        a = i * math.pi / 8 - math.pi / 2
        rr = r * ratios[i % 4]
        pts.append(f"{cx + math.cos(a) * rr:.1f},{cy + math.sin(a) * rr:.1f}")
    return "M" + " L".join(pts) + " Z"


class Canvas:
    def __init__(self, width, height, background=NIGHT):
        self.w, self.h = width, height
        self.parts = [f'<rect width="{width}" height="{height}" fill="{background}"/>']
        self.unit = width / 1320  # sizes below are written for a 1320 wide canvas

    def u(self, value):
        return value * self.unit

    def dust(self, rng, count, colors, box=None, quiet=None):
        """Far stars: small dots in key colours, faint. `quiet` is a (x0, y0, x1, y1, factor) box to thin out."""
        x0, y0, x1, y1 = box or (0, 0, self.w, self.h)
        for _ in range(count):
            x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
            opacity = rng.uniform(0.18, 0.55)
            if quiet and quiet[0] <= x <= quiet[2] and quiet[1] <= y <= quiet[3]:
                if rng.random() > quiet[4]:
                    continue
                opacity *= 0.6
            r = self.u(rng.choice([2, 2, 2.5, 3, 3, 4, 5, 7]) / 2)
            self.parts.append(
                f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.2f}" fill="{rng.choice(colors)}" opacity="{opacity:.2f}"/>'
            )

    def line(self, points, color, width, opacity=1.0, curve=True):
        if len(points) < 2:
            return
        d = f"M{points[0][0]:.1f},{points[0][1]:.1f}"
        if curve and len(points) > 2:
            for i in range(1, len(points)):
                p0 = points[i - 2] if i >= 2 else points[0]
                p1, p2 = points[i - 1], points[i]
                p3 = points[i + 1] if i + 1 < len(points) else p2
                c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
                c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
                d += f" C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}"
        else:
            for x, y in points[1:]:
                d += f" L{x:.1f},{y:.1f}"
        self.parts.append(
            f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width:.2f}" stroke-linecap="round" '
            f'stroke-linejoin="round" opacity="{opacity:.2f}"/>'
        )

    def edge(self, a, b, opacity, width):
        self.parts.append(
            f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{b[0]:.1f}" y2="{b[1]:.1f}" stroke="{INK}" '
            f'stroke-width="{width:.2f}" opacity="{opacity:.2f}" stroke-linecap="round"/>'
        )

    def dot(self, p, radius, color, opacity=1.0, ring=None):
        if ring:
            self.parts.append(
                f'<circle cx="{p[0]:.1f}" cy="{p[1]:.1f}" r="{radius + self.u(7):.2f}" fill="none" stroke="{ring}" '
                f'stroke-width="{self.u(2.5):.2f}" opacity="0.9"/>'
            )
        self.parts.append(
            f'<circle cx="{p[0]:.1f}" cy="{p[1]:.1f}" r="{radius:.2f}" fill="{color}" opacity="{opacity:.2f}"/>'
        )

    def gold_star(self, p, radius):
        self.parts.append(
            f'<path d="{star8(p[0], p[1], radius)}" fill="{GOLD}" stroke="{NIGHT}" stroke-width="{self.u(3):.2f}" '
            f'stroke-linejoin="round" paint-order="stroke"/>'
        )

    def svg(self):
        return (
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" height="{self.h}" '
            f'viewBox="0 0 {self.w} {self.h}">' + "".join(self.parts) + "</svg>"
        )


ROUTE = ["tidewater", "glasshouse", "low-orbit", "last-tram-home", "velvet-static"]


def energy_radius(canvas, energy):
    return canvas.u(7 + (energy - 4) * 1.3)


def draw_links(canvas, demo, slugs, index, edges, positions, box, rng, route=True, selected=None, dust=260, quiet=None,
               fit=False):
    """The Star Map in Links: dust, saved transitions as hairlines, songs as key-coloured stars, and (route=True)
    a gold route. `fit` keeps the chart's own shape, centred in the box; otherwise it fills the box."""
    colors = [key_color(row[3]) for row in demo.SONGS]
    rows = demo.SONGS
    canvas.dust(rng, dust, colors, quiet=quiet)
    x0, y0, x1, y1 = box
    width, height = x1 - x0, y1 - y0
    aspect = max(p[0] for p in positions)

    if fit:
        scale = min(width / aspect, height)
        ox, oy = x0 + (width - aspect * scale) / 2, y0 + (height - scale) / 2

        def place(i):
            return (ox + positions[i][0] * scale, oy + positions[i][1] * scale)
    else:
        def place(i):
            return (x0 + positions[i][0] / aspect * width, y0 + positions[i][1] * height)

    for a, b, status in edges:
        if status == "idea":
            continue
        canvas.edge(place(a), place(b), 0.34 if status == "played" else 0.2, canvas.u(1.8))
    route_ids = [index[s] for s in ROUTE]
    for i, row in enumerate(rows):
        if route and i in route_ids:
            continue
        canvas.dot(place(i), energy_radius(canvas, row[5]), colors[i], 0.95)
    if route:
        canvas.line([place(i) for i in route_ids], GOLD, canvas.u(6))
        for i in route_ids:
            canvas.gold_star(place(i), canvas.u(17))
    if selected is not None:
        canvas.dot(place(selected), energy_radius(canvas, rows[selected][5]), colors[selected], 1.0, ring=INK)


def draw_keys(canvas, demo, rng, center, radius):
    """The Star Map in Keys: songs laid around the key wheel, minor inside, major outside."""
    colors = [key_color(row[3]) for row in demo.SONGS]
    canvas.dust(rng, 220, colors)
    cx, cy = center
    spokes = []
    for n in range(1, 13):
        angle = math.radians(-90 + (n - 1) * 30)
        spokes.append(angle)
    for ring, factor in ((0.55, 0.1), (0.9, 0.14)):
        canvas.parts.append(
            f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{radius * ring:.1f}" fill="none" stroke="{INK}" '
            f'stroke-width="{canvas.u(1.6):.2f}" opacity="{factor + 0.06:.2f}"/>'
        )
    for angle in spokes:
        canvas.edge((cx + math.cos(angle) * radius * 0.3, cy + math.sin(angle) * radius * 0.3),
                    (cx + math.cos(angle) * radius * 1.08, cy + math.sin(angle) * radius * 1.08), 0.1, canvas.u(1.4))
    # Every key position gets its colour as a small mark, so the wheel reads even where no song sits.
    for n in range(1, 13):
        angle = spokes[n - 1]
        for letter, ring in (("A", 0.55), ("B", 0.9)):
            p = (cx + math.cos(angle) * radius * ring, cy + math.sin(angle) * radius * ring)
            canvas.dot(p, canvas.u(12), key_color(f"{n}{letter}"), 0.5)
    placed = {}
    for i, row in enumerate(demo.SONGS):
        number, letter = int(row[3][:-1]), row[3][-1]
        angle = spokes[number - 1]
        ring = 0.55 if letter == "A" else 0.9
        # Songs sharing a key fan out a little around its place.
        slot = placed.get(row[3], 0)
        placed[row[3]] = slot + 1
        spread = math.radians(7) * (slot - 0.5 * (slot > 0)) * (1 if slot % 2 else -1)
        r = radius * (ring + 0.045 * ((slot + 1) // 2) * (1 if slot % 2 else -1))
        p = (cx + math.cos(angle + spread) * r, cy + math.sin(angle + spread) * r)
        canvas.dot(p, energy_radius(canvas, row[5]) * 1.35, colors[i], 0.96)


def draw_one_song(canvas, demo, slugs, index, edges, rng, center_slug="glasshouse"):
    """One Song: a star in the middle, what comes before it above and what follows it below, four steps each."""
    colors = [key_color(row[3]) for row in demo.SONGS]
    canvas.dust(rng, 200, colors)
    centre = index[center_slug]
    outgoing, incoming = {}, {}
    for a, b, status in edges:
        if status == "idea":
            continue
        outgoing.setdefault(a, []).append(b)
        incoming.setdefault(b, []).append(a)

    def walk(table, steps):
        layers, seen, frontier = [], {centre}, [centre]
        for _ in range(steps):
            nxt = []
            for node in frontier:
                for other in table.get(node, []):
                    if other not in seen:
                        seen.add(other)
                        nxt.append(other)
            layers.append(nxt)
            frontier = nxt
        return layers

    cx, cy = canvas.w / 2, canvas.h * 0.5
    placed = {centre: (cx, cy)}
    for table, direction in ((outgoing, 1), (incoming, -1)):
        for depth, layer in enumerate(walk(table, 4), start=1):
            for n, node in enumerate(layer):
                if node in placed:
                    continue
                spread = (n - (len(layer) - 1) / 2) * canvas.w * 0.2
                x = cx + spread + math.sin(node * 1.3) * canvas.w * 0.03
                y = cy + direction * depth * canvas.h * 0.105
                placed[node] = (x, y)
    for a, b, status in edges:
        if status == "idea" or a not in placed or b not in placed:
            continue
        canvas.edge(placed[a], placed[b], 0.38, canvas.u(1.8))
    for node, p in placed.items():
        canvas.dot(p, energy_radius(canvas, demo.SONGS[node][5]) * 1.15, colors[node], 0.96,
                   ring=INK if node == centre else None)


def draw_booth(canvas, demo, slugs, index, edges, rng):
    """Booth is white on black. Here: a route lit gold through a few stars, on #000, no words."""
    colors = [key_color(row[3]) for row in demo.SONGS]
    canvas.dust(rng, 120, colors)
    route = [index[s] for s in ROUTE]
    n = len(route)
    points = []
    for k, node in enumerate(route):
        t = k / (n - 1)
        x = canvas.w * (0.14 + 0.72 * t)
        y = canvas.h * (0.66 - 0.32 * math.sin(t * math.pi * 0.9) + (0.04 if k % 2 else -0.02))
        points.append((x, y))
    canvas.line(points, GOLD, canvas.u(7))
    for node, p in zip(route[:-1], points[:-1]):
        canvas.dot(p, energy_radius(canvas, demo.SONGS[node][5]) * 1.5, colors[node], 1.0)
    canvas.gold_star(points[-1], canvas.u(26))


# ---- output ------------------------------------------------------------------------------------------------


def render(svg_text, name, scale_1x=0.5, workdir=None):
    os.makedirs(OUT, exist_ok=True)
    svg_path = os.path.join(workdir, name + ".svg")
    with open(svg_path, "w") as f:
        f.write(svg_text)
    big = os.path.join(workdir, name + "-2x.png")
    small = os.path.join(workdir, name + "-1x.png")
    subprocess.run(["rsvg-convert", svg_path, "-o", big], check=True)
    subprocess.run(["rsvg-convert", "-z", str(scale_1x), svg_path, "-o", small], check=True)
    subprocess.run(["cwebp", "-quiet", "-q", "84", "-m", "6", big, "-o", os.path.join(OUT, name + ".webp")], check=True)
    subprocess.run(["cwebp", "-quiet", "-q", "84", "-m", "6", small, "-o", os.path.join(OUT, name + "@1x.webp")], check=True)
    # A PNG fallback for browsers with no WebP; squeezed to a small palette when pngquant isn't around.
    shutil.copy(small, os.path.join(OUT, name + ".png"))


def main():
    for tool in ("rsvg-convert", "cwebp"):
        if shutil.which(tool) is None:
            sys.exit(f"{tool} not found (brew install librsvg webp)")
    demo = load_demo()
    slugs, index, edges = graph(demo)
    positions = layout(len(slugs), edges)
    work = tempfile.mkdtemp(prefix="starhop-site-art-")

    # The hero's sky banner, wide: plain Links with no route lit (the hop line is the first view's one gold). The
    # chart sits in the top part, because the page fades the banner to night behind the icon and headline.
    c = Canvas(2400, 1250)
    rng = random.Random(3)
    draw_links(c, demo, slugs, index, edges, positions, (2400 * 0.08, 1250 * 0.04, 2400 * 0.92, 1250 * 0.42), rng,
               route=False, dust=620, quiet=(0, 780, 2400, 1250, 0.35))
    render(c.svg(), "sky-wide", workdir=work)

    # The same for phones, taller and narrower, composed for its own shape.
    c = Canvas(1200, 1300)
    rng = random.Random(4)
    draw_links(c, demo, slugs, index, edges, positions, (1200 * 0.05, 1300 * 0.04, 1200 * 0.95, 1300 * 0.42), rng,
               route=False, dust=380, quiet=(0, 900, 1200, 1300, 0.35))
    render(c.svg(), "sky-narrow", workdir=work)

    # The Mac window in the hero: the Star Map in Links, 16:10, nothing lit.
    c = Canvas(2200, 1375)
    rng = random.Random(5)
    draw_links(c, demo, slugs, index, edges, positions, (2200 * 0.07, 1375 * 0.09, 2200 * 0.93, 1375 * 0.91), rng,
               route=False, dust=420, selected=index["glasshouse"])
    render(c.svg(), "screen-mac", workdir=work)

    # The iPhone shot in the hero: One Song on Glasshouse.
    c = Canvas(600, 1305)
    rng = random.Random(6)
    draw_one_song(c, demo, slugs, index, edges, rng)
    render(c.svg(), "screen-phone", workdir=work)

    # The picture beside the Star Map text: the Keys wheel on a phone.
    c = Canvas(600, 1305)
    rng = random.Random(7)
    draw_keys(c, demo, rng, (300, 650), 270)
    render(c.svg(), "screen-keys", workdir=work)

    # Booth's band: landscape, on pure black.
    c = Canvas(1300, 598, background="#000000")
    rng = random.Random(8)
    draw_booth(c, demo, slugs, index, edges, rng)
    render(c.svg(), "booth", workdir=work)

    # The Open Graph card's sky (og.png is composed from it by Tools/site/make-og.mjs).
    c = Canvas(1200, 630)
    rng = random.Random(9)
    draw_links(c, demo, slugs, index, edges, positions, (1200 * 0.36, 630 * 0.1, 1200 * 0.96, 630 * 0.9), rng, dust=220, fit=True)
    build = os.path.join(ROOT, "build", "site")
    os.makedirs(build, exist_ok=True)
    with open(os.path.join(work, "og-sky.svg"), "w") as f:
        f.write(c.svg())
    subprocess.run(["rsvg-convert", os.path.join(work, "og-sky.svg"), "-o", os.path.join(build, "og-sky.png")], check=True)
    shutil.rmtree(work, ignore_errors=True)
    print("wrote", ", ".join(sorted(f for f in os.listdir(OUT) if f.startswith(("sky", "screen", "booth")))))


if __name__ == "__main__":
    main()
