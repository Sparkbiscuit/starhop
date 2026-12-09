#!/usr/bin/env python3
"""Icon variants for a store test (Product Page Optimization), 2026-12-09, Nick's yes ("Whatever you gotta do, go for
it"). Marketing's read: the search card reads as a stargazing app beside DJ tools (docs/marketing/1.2-input.md). The
icon is half of that. These keep Nick's One hop (round 4: the sand figure, the gold hop, its four layers) and change
one thing each, so the test says which thing matters:

    python3 -I Tools/icon/variants.py            # build/icon/variants/<name>/: an Icon Composer document and its looks
    python3 -I Tools/icon/variants.py sheet      # also docs/design/icon-variants/sheet.png, the one Nick sees

- **bold:** the same figure and framing, with the hop made to carry at 60 pt (the search card's size): the gold
  run's sand twice as wide and thicker, and the light on its two heaps larger and stronger. (A closer window can't
  work: the hop already spans the tile, so zooming in pushes its heaps off it.)
- **plate:** the same framing, with the nebula replaced by a dark sounding plate (graphite, brushed along the rise,
  a soft sheen where it shakes). The sand then reads as sound made visible, not as a galaxy.
- **bold-plate:** both.

Sketch-grade, for Nick's pick before anything goes into a build (docs/design/icon.md: concepts before craft). The
winner becomes an alternate icon in the binary for the test; the shipped icon doesn't change unless Nick says so.
"""
import math
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import round2 as r2  # noqa: E402
import round4_sand as r4  # noqa: E402
import sand_icon as si  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "build", "icon", "variants")
DOCS = os.path.join(ROOT, "docs", "design", "icon-variants")
S = r4.S
CURRENT = os.path.join(ROOT, "docs", "design", "icon-round4", "final", "AppIcon.icon")


def bold_layers():
    """sand_icon.layers() with the hop made to carry at 60 pt: the gold run's sand twice as wide and thicker, and the
    light on its two heaps larger and stronger. The rest of the figure is the approved one."""
    plate = r4.FIGURE()
    u, g = r4.grid(plate)
    pts = r4.crossings(plate, u, g)
    a, b = r4.HOP
    run_pts = r4.route(plate, pts[a], pts[b], u, g)
    gold = (run_pts + [pts[r4.NOW]] * 3, 40)
    colour = r4.by_rise(r4.COOL)
    heap, dust = 1.4, 0.0018
    sand_plain = r4.sand(plate, colour, heap=heap, dust=dust, gold=gold, part="plain")
    sand_gold = r4.sand(plate, colour, width=22.0, heap=heap, grains=1800000, dust=0.0, gold=gold, part="gold")
    ldefs, lbody = r4.light([pts[r4.NOW]], [r2.GOLD], r=170, opacity=0.85)
    d2, b2 = r4.light([pts[a]], [colour(*pts[a])], r=110, opacity=0.45)
    ldefs, lbody = ldefs + d2.replace('id="l0"', 'id="l1"'), lbody + b2.replace("#l0", "#l1")
    return plate, [
        ("Light", si.layer_svg(lbody, ldefs), {"glass": False, "blend-mode": "plus-lighter"}, None),
        ("Hop", si.layer_svg(sand_gold), {"glass": True}, {"kind": "neutral", "opacity": 0.5}),
        ("Sand", si.layer_svg(sand_plain), {"glass": False, "opacity-specializations": si.QUIET}, None),
    ]


def metal_plate(out):
    """A dark sounding plate: graphite, brushed along the rise, a soft sheen where the plate shakes most."""
    sheen = "exp(-pow((X/W+Y/H-1.02),2)/0.05)"
    geq = (f"r='11+7*{sheen}+18*random(1)':g='13+8*{sheen}+18*random(1)':b='19+11*{sheen}+18*random(1)'")
    vf = f"geq={geq},rotate=PI/4:fillcolor=0x0B0D13,avgblur=sizeX=40:sizeY=1,rotate=-PI/4:fillcolor=0x0B0D13," \
         f"crop={S}:{S},vignette=PI/5,format=rgb24"
    big = int(S * 1.5)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", f"color=c=0x0B0D13:s={big}x{big}",
                    "-frames:v", "1", "-vf", vf, out], check=True)
    return out


def build(name):
    root = os.path.join(OUT, name, "AppIcon.icon")
    si.OUT = os.path.join(OUT, name)
    os.makedirs(os.path.join(si.OUT, "layers"), exist_ok=True)
    plate, groups = bold_layers() if name.startswith("bold") else si.layers()
    plate_path = os.path.join(si.OUT, "layers", "plate.png")
    if name.endswith("plate"):
        metal_plate(plate_path)
    elif not os.path.exists(plate_path):
        shutil.copy(os.path.join(CURRENT, "Assets", "plate.png"), plate_path)
    si.write_icon(root, groups, plate_path)
    return root


def looks(name, root):
    out = os.path.join(OUT, name)
    files = {}
    for look in (("iOS", "Dark"), ("iOS", "TintedDark")):
        files[look] = si.export(root, os.path.join(out, f"{look[0]}-{look[1]}.png"), *look)
    files["180"] = si.export(root, os.path.join(out, "iOS-Dark-180.png"), "iOS", "Dark", size=180)
    return files


def sheet(results):
    """One row per icon: at 1024 (Dark), at 60 pt and smaller (180, 120 and 87 px), then Tinted Dark, labelled.
    The SVG sits in OUT and names its images relatively, since rsvg-convert reads only files under its own folder."""
    os.makedirs(DOCS, exist_ok=True)
    rel = lambda f: os.path.relpath(f, OUT)  # noqa: E731
    W, H = 1400, 420 * len(results) + 120
    body = f'<rect width="{W}" height="{H}" fill="#06080D"/>'
    body += ('<text x="60" y="70" font-family="Helvetica Neue" font-size="36" font-weight="700" fill="#E8ECF4">'
             'Icon variants for the store test: One hop as approved, and three changes</text>')
    for i, (n, f) in enumerate(results.items()):
        y = 120 + i * 420
        body += (f'<text x="60" y="{y + 40}" font-family="Helvetica Neue" font-size="30" font-weight="700" '
                 f'fill="#E8ECF4">{n}</text>')
        body += f'<image xlink:href="{rel(f[("iOS", "Dark")])}" x="60" y="{y + 60}" width="340" height="340"/>'
        for x, size in ((460, 180), (680, 120), (840, 87)):
            body += f'<image xlink:href="{rel(f["180"])}" x="{x}" y="{y + 60}" width="{size}" height="{size}"/>'
        body += f'<image xlink:href="{rel(f[("iOS", "TintedDark")])}" x="980" y="{y + 60}" width="340" height="340"/>'
    src = os.path.join(OUT, "sheet.svg")
    with open(src, "w") as fh:
        fh.write(f'<svg {r2.NS} width="{W}" height="{H}" viewBox="0 0 {W} {H}">{body}</svg>')
    path = os.path.join(DOCS, "sheet.png")
    subprocess.run(["rsvg-convert", "-o", path, src], check=True)
    return path


def main(args):
    os.makedirs(OUT, exist_ok=True)
    results = {"now (approved)": looks("now", CURRENT)}
    for name in ("bold", "plate", "bold-plate"):
        root = build(name)
        print("wrote", os.path.relpath(root, ROOT))
        results[name] = looks(name, root)
    if "sheet" in args:
        print("wrote", os.path.relpath(sheet(results), ROOT))


if __name__ == "__main__":
    main(sys.argv[1:])
