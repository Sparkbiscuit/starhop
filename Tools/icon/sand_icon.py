#!/usr/bin/env python3
"""Starhop's app icon: round 4's One hop (Nick's pick, 2026-11-29), finished as an Icon Composer document.

    python3 -I Tools/icon/sand_icon.py              # docs/design/icon-round4/final/AppIcon.icon, looks in build/icon/sand/
    python3 -I Tools/icon/sand_icon.py sheets       # also the sheets Nick sees, home.png and looks.png beside it
    python3 -I Tools/icon/sand_icon.py --app        # writes App/Resources/AppIcon.icon: the wiring step, once
                                                    # Nick has seen the sheets (the lead's call, not the AD's)

The figure is round 4's (Tools/icon/round4_sand.py, FIGURE, HOP and NOW): sand on a sounding plate, gathered on
the lines that stay still and heaped where they cross, seen through a turned window so nothing lines up with the
tile. One run of sand between two heaps is gold: the Star Map's hop, rising to the song that's playing.

Four layers, front to back (docs/design/icon.md, "Round 4"):

- **Light**: a soft round light over the hop's two heaps, plus-lighter, so it adds and never greys.
- **Hop**: the gold run. The one Liquid Glass layer, so the system lights it as glass and it lifts off the plate.
- **Sand**: the rest of the figure, flat, in the cool key colours.
- **Plate**: the nebula. The plate glows where it shakes (the cells between the lines) in the deep violets and
  blues of the key wheel, under drifting cloud, so the sand reads as the still lines through it.

iOS derives Dark, Clear and Tinted from these layers; the sheets check each, and 29pt. Needs rsvg-convert,
ffmpeg and Xcode (ictool).
"""
import json
import math
import os
import random
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import round2 as r2  # noqa: E402
import round4_sand as r4  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "build", "icon", "sand")
APP_ICON = os.path.join(ROOT, "App", "Resources", "AppIcon.icon")
ICTOOL = "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
S = r4.S
NIGHT = "#070A14"


def hexrgb(c):
    return [int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]


def run(args):
    result = subprocess.run(args, capture_output=True)
    if result.returncode:
        raise SystemExit(result.stderr.decode()[:2000] or f"failed: {args[0]}")


# The plate: a nebula where the plate shakes --------------------------------------------------------------------

class Noise:
    """Smooth value noise, a few octaves, wrapping every unit (so warped lookups can wander off the tile)."""

    def __init__(self, seed, octaves=((3, 0.5), (6, 0.3), (12, 0.2))):
        rnd = random.Random(seed)
        self.octaves = [(n, a, [[rnd.random() for _ in range(n)] for _ in range(n)]) for n, a in octaves]

    def __call__(self, x, y):
        total = 0.0
        for n, a, g in self.octaves:
            gx, gy = x * n, y * n
            fi, fj = math.floor(gx), math.floor(gy)
            fx, fy = gx - fi, gy - fj
            i, j, i1, j1 = fi % n, fj % n, (fi + 1) % n, (fj + 1) % n
            fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
            top = g[j][i] + (g[j][i1] - g[j][i]) * fx
            bottom = g[j1][i] + (g[j1][i1] - g[j1][i]) * fx
            total += a * (top + (bottom - top) * fy)
        return total


def deep(k, t):
    return r2.mix(r2.KEY_DEEP[k], r2.KEY_A[k], t)


# The nebula's colours along the rise (lower left to upper right): violet and magenta under the sand's blues.
NEBULA = [deep(7, 0.2), deep(8, 0.25), deep(9, 0.3), deep(10, 0.25), deep(11, 0.15), deep(12, 0.15)]


def mixf(a, b, t):
    t = max(0.0, min(1.0, t))
    return [a[q] + (b[q] - a[q]) * t for q in range(3)]


class Perlin:
    """Gradient noise, fBm over a few octaves (value noise leaves a grid in the clouds). Wraps every `period`."""

    def __init__(self, seed, octaves=6, base=2.5, gain=0.55, period=64):
        rnd = random.Random(seed)
        self.p, self.octaves, self.base, self.gain = period, octaves, base, gain
        self.g = [[(math.cos(a), math.sin(a)) for a in (rnd.random() * 2 * math.pi for _ in range(period))]
                  for _ in range(period)]

    def one(self, x, y):
        fi, fj = math.floor(x), math.floor(y)
        fx, fy = x - fi, y - fj
        n, g = self.p, self.g
        i0, j0, i1, j1 = fi % n, fj % n, (fi + 1) % n, (fj + 1) % n
        a, b = g[j0][i0], g[j0][i1]
        c, d = g[j1][i0], g[j1][i1]
        v00, v10 = a[0] * fx + a[1] * fy, b[0] * (fx - 1) + b[1] * fy
        v01, v11 = c[0] * fx + c[1] * (fy - 1), d[0] * (fx - 1) + d[1] * (fy - 1)
        u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
        v = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
        top, bottom = v00 + (v10 - v00) * u, v01 + (v11 - v01) * u
        return top + (bottom - top) * v

    def __call__(self, x, y):
        total, amp, f = 0.0, 1.0, self.base
        for k in range(self.octaves):
            total += amp * self.one(x * f + k * 7.31, y * f + k * 3.17)
            amp, f = amp * self.gain, f * 2.03
        return total


def plate_png(plate, out, n=512, strength=1.15, seed=5):
    """The plate as a raster (no numpy here): n x n, scaled to 1024 by ffmpeg, then a whisper of grain so the dark
    gradients don't band. A cloud bank drifting along the rise (as the trailer's look A), gently warped, with faint
    dust lanes, coloured magenta to violet to blue to teal along its length, a little brighter where the plate
    shakes."""
    cloud_n, lane_n = Perlin(seed), Perlin(seed + 1, octaves=4, base=3.0, gain=0.5)
    wx, wy, hue_n = (Perlin(seed + k, octaves=3, base=1.5, gain=0.5) for k in (2, 3, 4))
    cell = S / n
    us = [[plate.at((i + 0.5) * cell, (j + 0.5) * cell)[0] for i in range(n)] for j in range(n)]
    top = sorted(abs(v) for row in us for v in row)[int(n * n * 0.97)]
    base = hexrgb(NIGHT)
    stops = [hexrgb(c) for c in NEBULA]
    data = bytearray()
    for j in range(n):
        for i in range(n):
            x, y = (i + 0.5) / n, (j + 0.5) / n
            px, py = x + 0.16 * wx(x, y), y + 0.16 * wy(x, y)
            d = cloud_n(px, py)
            # The bank: a slab across the tile along the rise, its edges billowing with the cloud.
            off = (x + y - 1) - 0.06 + 0.25 * d
            bank = math.exp(-off * off / 0.15)
            cloud = r4.smooth(-0.3, 0.55, d + 0.5 * bank - 0.25) ** 1.6
            cloud *= 1 - 0.65 * r4.smooth(0.3, 0.72, math.hypot(x - 0.5, y - 0.48))
            lane = 1 - abs(lane_n(px, py))
            cloud *= 1 - 0.45 * r4.smooth(0.82, 0.97, lane)
            shake = r4.smooth(0.1, 1.0, abs(us[j][i]) / top)
            k = strength * cloud * (0.75 + 0.25 * shake)
            along = (x + (1 - y)) / 2 + 0.12 * hue_n(x, y)
            f = min(0.999, max(0.0, along)) * (len(stops) - 1)
            a, t = int(f), f - int(f)
            c = mixf(stops[a], stops[a + 1], t)
            c = mixf(c, [min(1.0, v * 1.6) for v in c], r4.smooth(0.45, 0.9, cloud))
            data += bytes(int(255 * min(1.0, base[q] + (c[q] - base[q]) * k)) for q in range(3))
    raw = out[:-4] + ".ppm"
    with open(raw, "wb") as f:
        f.write(f"P6 {n} {n} 255\n".encode() + bytes(data))
    run(["ffmpeg", "-v", "error", "-y", "-i", raw, "-vf",
         f"scale={S}:{S}:flags=bicubic,gblur=sigma=1.5,noise=alls=3:allf=u,format=rgb24", out])
    os.remove(raw)
    return out


# The other layers ----------------------------------------------------------------------------------------------

def layer_svg(body, defs=""):
    return f'<svg {r2.NS} width="{S}" height="{S}" viewBox="0 0 {S} {S}"><defs>{defs}</defs>{body}</svg>'


def layers():
    """The figure, and the three drawn layers as (name, SVG text, layer settings, shadow), front to back."""
    plate = r4.FIGURE()
    u, g = r4.grid(plate)
    pts = r4.crossings(plate, u, g)
    a, b = r4.HOP
    run_pts = r4.route(plate, pts[a], pts[b], u, g)
    gold = (run_pts + [pts[r4.NOW]] * 3, 24)
    colour = r4.by_rise(r4.COOL)
    # Half the stray sand of the sketch: over the nebula, more reads as static.
    heap, dust = 1.4, 0.0018
    sand_plain = r4.sand(plate, colour, heap=heap, dust=dust, gold=gold, part="plain")
    sand_gold = r4.sand(plate, colour, heap=heap, dust=dust, gold=gold, part="gold")
    # The song that's playing is the brightest light; the heap the hop leaves from, quieter.
    ldefs, lbody = r4.light([pts[r4.NOW]], [r2.GOLD], r=118, opacity=0.62)
    d2, b2 = r4.light([pts[a]], [colour(*pts[a])], r=78, opacity=0.3)
    ldefs, lbody = ldefs + d2.replace('id="l0"', 'id="l1"'), lbody + b2.replace("#l0", "#l1")
    return plate, [
        ("Light", layer_svg(lbody, ldefs), {"glass": False, "blend-mode": "plus-lighter"}, None),
        # The gold sand itself is the glass: Liquid Glass keeps the grain and gives the run an edge and a lift.
        # (A smooth glass ribbon along the run read as paint; docs/design/icon.md.)
        ("Hop", layer_svg(sand_gold), {"glass": True}, {"kind": "neutral", "opacity": 0.5}),
        # Tinted and Clear turn every line one colour, so there the rest of the sand steps back and the hop leads.
        ("Sand", layer_svg(sand_plain), {"glass": False, "opacity-specializations": QUIET}, None),
    ]


# Tinted and Clear: the sand at a quarter and the nebula a little over half, so in Tinted Dark too the hop is the
# brightest thing (at 0.42 and a full plate, Tinted Dark sank it into the paths' dim purple).
QUIET = [{"value": 1.0}, {"appearance": "tinted", "value": 0.25}]
PLATE_TINTED = [{"value": 1.0}, {"appearance": "tinted", "value": 0.55}]


def write_icon(root, groups, plate_path):
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(os.path.join(root, "Assets"))
    entries = []
    for name, svg_text, layer, shadow in groups:
        image = f"{name.lower()}.png"
        png = os.path.join(OUT, "layers", image)
        r2.render(svg_text, png)
        shutil.copy(png, os.path.join(root, "Assets", image))
        entries.append({"layers": [dict(layer, **{"image-name": image, "name": name})],
                        "shadow": shadow or {"kind": "none", "opacity": 0},
                        "translucency": {"enabled": False, "value": 0}})
    shutil.copy(plate_path, os.path.join(root, "Assets", "plate.png"))
    entries.append({"layers": [{"glass": False, "image-name": "plate.png", "name": "Plate",
                                "opacity-specializations": PLATE_TINTED}],
                    "shadow": {"kind": "none", "opacity": 0}, "translucency": {"enabled": False, "value": 0}})
    rgb = ",".join(f"{v:.5f}" for v in hexrgb(NIGHT))
    with open(os.path.join(root, "icon.json"), "w") as f:
        json.dump({"fill": {"solid": f"srgb:{rgb},1.00000"}, "groups": entries,
                   "supported-platforms": {"squares": "shared"}}, f, indent=2, sort_keys=True)
        f.write("\n")
    return root


LOOKS = [("iOS", "Default"), ("iOS", "Dark"), ("iOS", "ClearLight"), ("iOS", "ClearDark"), ("iOS", "TintedLight"),
         ("iOS", "TintedDark"), ("macOS", "Default"), ("macOS", "Dark")]


def export(icon, out, platform, rendition, size=1024):
    run([ICTOOL, icon, "--export-image", "--output-file", out, "--platform", platform, "--rendition", rendition,
         "--width", str(size), "--height", str(size), "--scale", "1"])
    return out


def build(root):
    """Writes the .icon at root and renders its looks into OUT."""
    os.makedirs(os.path.join(OUT, "layers"), exist_ok=True)
    plate, groups = layers()
    plate_path = os.path.join(OUT, "layers", "plate.png")
    if not os.path.exists(plate_path):
        plate_png(plate, plate_path)
    write_icon(root, groups, plate_path)
    return {look: export(root, os.path.join(OUT, f"{look[0]}-{look[1]}.png"), *look) for look in LOOKS}


# The sheets Nick sees ------------------------------------------------------------------------------------------

DOCS = os.path.join(ROOT, "docs", "design", "icon-round4", "final")
FONT = "Helvetica Neue"
WALL = {False: ("#E8E2D6", "#C9C1B2"), True: ("#141A26", "#06080D")}


def esc(text):
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def sheet(name, width, height, defs, body):
    src = os.path.join(OUT, f"{name}.svg")
    with open(src, "w") as f:
        f.write(f'<svg {r2.NS} width="{width}" height="{height}" viewBox="0 0 {width} {height}"><defs>{defs}</defs>'
                f'<rect width="{width}" height="{height}" fill="#0B0B0D"/>{body}</svg>')
    os.makedirs(DOCS, exist_ok=True)
    out = os.path.join(DOCS, f"{name}.png")
    run(["rsvg-convert", "-o", out, src])
    return out


def heading(x, y, title, note):
    return (f'<text x="{x}" y="{y}" font-family="{FONT}" font-size="64" font-weight="700" fill="#FFFFFF">'
            f'{esc(title)}</text><text x="{x}" y="{y + 60}" font-family="{FONT}" font-size="32" fill="#A5ABB8">'
            f'{esc(note)}</text>')


def home_sheet(looks):
    """In place: an iPhone Home Screen in dark and light, and the Mac's Dock (Tools/icon/finals.py draws them)."""
    import finals
    width, height, scale = 2160, 2700, 2
    defs, body = "", heading(80, 120, "Starhop's icon: One hop, finished",
                              "Round 4's sand figure in Liquid Glass. The gold hop is the glass; the plate is the nebula.")
    d, b = finals.home_screen(looks[("iOS", "Dark")], True, 80, 240, scale, 1)
    defs, body = defs + d, body + b
    d, b = finals.home_screen(looks[("iOS", "Default")], False, 80 + 402 * scale + 120, 240, scale, 2)
    defs, body = defs + d, body + b
    d, b = finals.dock(looks[("macOS", "Default")], 120, 240 + 874 * scale + 60, 1.96)
    return sheet("home", width, height, defs + d, body + b)


LOOK_CARDS = [(("iOS", "Default"), "Light", False), (("iOS", "Dark"), "Dark", True),
              (("iOS", "TintedLight"), "Tinted light", False), (("iOS", "TintedDark"), "Tinted dark", True),
              (("iOS", "ClearLight"), "Clear light", False), (("iOS", "ClearDark"), "Clear dark", True),
              (("macOS", "Default"), "Mac", False), (("macOS", "Dark"), "Mac, dark", True)]
LAYER_CARDS = [("light", "Light", "Plus-lighter: the heaps' glow, gold for the song that's playing."),
               ("hop", "Hop", "The Liquid Glass layer: the gold sand itself."),
               ("sand", "Sand", "Flat. Steps back in Tinted and Clear so the hop leads."),
               ("plate", "Plate", "The nebula, brightest where the plate shakes.")]


def looks_sheet(looks):
    """Every appearance on its own wallpaper, the four layers apart, and the small sizes at their real pixels."""
    width, m, cell, icon = 2160, 80, 500, 400
    defs, body = "", heading(m, 120, "Every look, the layers, and small",
                             "iOS 26 makes Dark, Tinted and Clear from the layers. In Tinted and Clear the sand steps "
                             "back so the gold hop still leads.")
    y = 240
    for k, (look, label, dark) in enumerate(LOOK_CARDS):
        col, row = k % 4, k // 4
        x, yy = m + col * cell, y + row * (cell + 70)
        top, bottom = WALL[dark]
        defs += (f'<linearGradient id="w{k}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/>'
                 f'<stop offset="1" stop-color="{bottom}"/></linearGradient>')
        body += f'<rect x="{x}" y="{yy}" width="{cell - 40}" height="{cell - 40}" rx="28" fill="url(#w{k})"/>'
        o = (cell - 40 - icon) / 2
        body += f'<image xlink:href="{looks[look]}" x="{x + o}" y="{yy + o}" width="{icon}" height="{icon}"/>'
        body += (f'<text x="{x}" y="{yy + cell + 6}" font-family="{FONT}" font-size="30" font-weight="600" '
                 f'fill="#FFFFFF">{label}</text>')
    y += 2 * (cell + 70) + 40
    body += (f'<text x="{m}" y="{y}" font-family="{FONT}" font-size="40" font-weight="700" fill="#FFFFFF">'
             f'The four layers, front to back</text>')
    y += 40
    for k, (image, label, note) in enumerate(LAYER_CARDS):
        x = m + k * cell
        body += f'<rect x="{x}" y="{y}" width="{icon}" height="{icon}" rx="24" fill="{NIGHT}"/>'
        body += (f'<image xlink:href="{os.path.join(OUT, "layers", image + ".png")}" x="{x}" y="{y}" '
                 f'width="{icon}" height="{icon}"/>')
        body += (f'<text x="{x}" y="{y + icon + 46}" font-family="{FONT}" font-size="30" font-weight="600" '
                 f'fill="#FFFFFF">{label}</text>')
        words, line, yy = note.split(), "", y + icon + 86
        for w in words:
            if len(line) + len(w) > 30:
                body += (f'<text x="{x}" y="{yy}" font-family="{FONT}" font-size="24" fill="#A5ABB8">'
                         f'{esc(line.strip())}</text>')
                line, yy = "", yy + 32
            line += w + " "
        body += f'<text x="{x}" y="{yy}" font-family="{FONT}" font-size="24" fill="#A5ABB8">{esc(line.strip())}</text>'
    y += icon + 250
    body += (f'<text x="{m}" y="{y}" font-family="{FONT}" font-size="40" font-weight="700" fill="#FFFFFF">'
             f'Small, at real pixels</text>')
    body += (f'<text x="{m}" y="{y + 44}" font-family="{FONT}" font-size="26" fill="#A5ABB8">29pt Settings at 1x, '
             f'2x and 3x, 40pt Spotlight at 3x, 60pt Home Screen at 3x.</text>')
    y += 80
    sizes, band = [29, 58, 87, 120, 180], 260
    for half, (look, dark) in enumerate(((("iOS", "Dark"), True), (("iOS", "Default"), False))):
        x = m + half * (width - 2 * m) / 2
        bw = (width - 2 * m) / 2
        body += f'<rect x="{x}" y="{y}" width="{bw}" height="{band}" fill="{WALL[dark][0]}"/>'
        xx = x + 40
        for s in sizes:
            cid = f"s{half}{s}"
            defs += (f'<clipPath id="{cid}"><rect x="{xx}" y="{y + band - 40 - s}" width="{s}" height="{s}" '
                     f'rx="{s * 0.2237:.1f}"/></clipPath>')
            body += (f'<image xlink:href="{looks[look]}" x="{xx}" y="{y + band - 40 - s}" width="{s}" height="{s}" '
                     f'clip-path="url(#{cid})"/>')
            xx += s + 36
    height = int(y + band + m)
    return sheet("looks", width, height, defs, body)


def main(args):
    if "--fresh-plate" in args:
        args.remove("--fresh-plate")
        path = os.path.join(OUT, "layers", "plate.png")
        if os.path.exists(path):
            os.remove(path)
    if args == ["plate"]:
        os.makedirs(os.path.join(OUT, "layers"), exist_ok=True)
        print("wrote", plate_png(r4.FIGURE(), os.path.join(OUT, "layers", "plate.png")))
        return
    root = APP_ICON if "--app" in args else os.path.join(DOCS, "AppIcon.icon")
    os.makedirs(os.path.dirname(root), exist_ok=True)
    looks = build(root)
    print("wrote", os.path.relpath(root, ROOT))
    if "sheets" in args:
        print("wrote", os.path.relpath(home_sheet(looks), ROOT))
        print("wrote", os.path.relpath(looks_sheet(looks), ROOT))


if __name__ == "__main__":
    main(sys.argv[1:])
