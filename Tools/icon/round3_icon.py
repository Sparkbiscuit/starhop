#!/usr/bin/env python3
"""Icon round 3, Nick's pick (2026-11-29): between The Fifth, tied and the sound figure, with nebula and glow
that work with Liquid Glass.

    python3 -I Tools/icon/round3_icon.py [key ...]

The knot is the figure of a fifth (3:2), tied with over and under. From the sound figure it takes what Nick saw
in Chladni's sand: lines that glow, bright nodes where lines cross, and light gathered in the cells between
them. The plate's own 3:2 figures are four- and eight-fold symmetric (a cross in a circle, an eight-pointed
burst), so they're out; the knot keeps its shape and the plate gives it its light.

Every take is an Icon Composer document in layers, front first: the nodes (additive light), the cords (glass),
the bloom under them (additive light) and the nebula (flat), on a night fill. Writes build/icon/round3/takes/.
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
OUT = os.path.join(ROOT, "build", "icon", "round3", "takes")
ICTOOL = "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
S = 1024
NIGHT = r2.NIGHT
WHEEL = [r2.KEY_A[k] for k in (8, 9, 10, 11, 12, 1)]


def walk(stops, f):
    k = (f % 1.0) * len(stops)
    i = int(k) % len(stops)
    return r2.mix(stops[i], stops[(i + 1) % len(stops)], k - int(k))


def knot(n=1440, ax=376, ay=358):
    """The 3:2 knot: its points, the indices where a strand passes over, and the crossings."""
    pts = [(512 + ax * math.sin(3 * t + math.pi / 2), 512 + ay * math.sin(2 * t))
           for t in (2 * math.pi * i / n for i in range(n))]

    def cross(a, b, c, d):
        (x1, y1), (x2, y2), (x3, y3), (x4, y4) = a, b, c, d
        den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
        if abs(den) < 1e-9:
            return False
        t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
        u = ((x1 - x3) * (y1 - y2) - (y1 - y3) * (x1 - x2)) / den
        return 0 <= t <= 1 and 0 <= u <= 1

    pairs = []
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        for j in range(i + 2, n):
            if i == 0 and j == n - 1:
                continue
            c, d = pts[j], pts[(j + 1) % n]
            if max(a[0], b[0]) < min(c[0], d[0]) or max(c[0], d[0]) < min(a[0], b[0]):
                continue
            if max(a[1], b[1]) < min(c[1], d[1]) or max(c[1], d[1]) < min(a[1], b[1]):
                continue
            if cross(a, b, c, d):
                pairs.append((i, j))
    events = sorted(e for p in pairs for e in p)
    overs = [e for k, e in enumerate(events) if k % 2 == 0]
    return pts, overs, [pts[i] for i, _ in pairs]


def offset_path(pts, i0, i1, off):
    n = len(pts)
    out = []
    for i in range(i0, i1 + 1):
        (x0, y0), (x1, y1) = pts[(i - 1) % n], pts[(i + 1) % n]
        dx, dy = x1 - x0, y1 - y0
        m = math.hypot(dx, dy)
        x, y = pts[i % n]
        out.append(f"{x - dy / m * off:.1f},{y + dx / m * off:.1f}")
    return "M" + " L".join(out)


def cords(pts, overs, strands, pitch, width, gap, colour_at=None, step=24):
    """The knot's cords with over and under: strands are colours (None means walk the wheel along the cord)."""
    n = len(pts)
    span = pitch * (len(strands) - 1) + width

    def run(i0, i1, halo):
        out = ""
        if halo:
            out += (f'<path d="{offset_path(pts, i0, i1, 0)}" fill="none" stroke="#000" stroke-width="{span + 2 * gap}" '
                    f'style="mix-blend-mode:normal" data-halo="1"/>')
            i0, i1 = i0 - 2, i1 + 2
        for k, colour in enumerate(strands):
            off = (k - (len(strands) - 1) / 2) * pitch
            if colour is None:
                for a in range(i0, i1, step):
                    b = min(a + step, i1)
                    out += (f'<path d="{offset_path(pts, a, b + 1, off)}" fill="none" stroke="{colour_at(a % n / n)}" '
                            f'stroke-width="{width}"/>')
            else:
                out += f'<path d="{offset_path(pts, i0, i1, off)}" fill="none" stroke="{colour}" stroke-width="{width}"/>'
        return out

    body = run(0, n, False)
    for e in overs:
        body += run(e - 40, e + 40, True)
    return body, span


def layer_svg(body, defs=""):
    return f'<svg {r2.NS} width="{S}" height="{S}" viewBox="0 0 {S} {S}"><defs>{defs}</defs>{body}</svg>'


def cut_layer(cord_body):
    """Cords where each halo erases what lies under it: drawn in order, a halo is painted with the destination
    cut out by a mask so the layer stays transparent there."""
    parts = cord_body.split("<path")[1:]
    defs, body, k = "", "", 0
    group = ""
    for p in parts:
        tag = "<path" + p
        if 'data-halo="1"' in tag:
            # Everything drawn so far loses the halo's shape, then the over strand is drawn on top.
            mid = f"m{k}"
            defs += (f'<mask id="{mid}" maskUnits="userSpaceOnUse" x="0" y="0" width="{S}" height="{S}">'
                     f'<rect width="{S}" height="{S}" fill="#fff"/>{tag.replace("#000", "#000")}</mask>')
            group = f'<g mask="url(#{mid})">{group}</g>'
            k += 1
        else:
            group += tag
    return layer_svg(group, defs)


def nebula(lobes, blur=58):
    body = "".join(f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{c}" fill-opacity="{o}"/>'
                   for x, y, rx, ry, c, o in lobes)
    defs = f'<filter id="b" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="{blur}"/></filter>'
    return layer_svg(f'<g filter="url(#b)">{body}</g>', defs)


def bloom(cord_body, blur=16, opacity=0.75):
    plain = "".join("<path" + p for p in cord_body.split("<path")[1:] if 'data-halo="1"' not in p)
    defs = f'<filter id="g" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="{blur}"/></filter>'
    return layer_svg(f'<g filter="url(#g)" opacity="{opacity}">{plain}</g>', defs)


def nodes(points, gold_at, r=64):
    defs, body = "", ""
    for k, (x, y) in enumerate(points):
        hot = r2.GOLD if k == gold_at else "#CFE3FF"
        rr = r * (1.35 if k == gold_at else 1.0)
        defs += (f'<radialGradient id="n{k}"><stop offset="0" stop-color="#FFFFFF"/><stop offset="0.12" '
                 f'stop-color="#FFFFFF"/><stop offset="0.3" stop-color="{hot}" stop-opacity="0.75"/><stop offset="1" '
                 f'stop-color="{hot}" stop-opacity="0"/></radialGradient>')
        body += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{rr:.1f}" fill="url(#n{k})"/>'
    return layer_svg(body, defs)


def deep(k, t):
    return r2.mix(r2.KEY_DEEP[k], r2.KEY_A[k], t)


LOBES = [  # the knot's cells, lit like a sounding plate: x, y, rx, ry, colour, opacity
    (286, 318, 250, 190, deep(9, 0.45), 0.42), (742, 330, 240, 180, deep(11, 0.4), 0.36),
    (300, 712, 230, 180, deep(7, 0.4), 0.30), (730, 700, 240, 190, deep(12, 0.35), 0.32),
    (512, 520, 160, 230, deep(10, 0.45), 0.30),
]


PLATE = os.path.join(OUT, "nebula-plate.png")  # the trailer's nebula, from lookdev.py deep --set stars=0, graded


def plate():
    # rsvg reads images only from the SVG's own folder or below it, and the layer SVGs are written to layers/.
    here = os.path.join(OUT, "layers", "nebula-plate.png")
    os.makedirs(os.path.dirname(here), exist_ok=True)
    shutil.copy(PLATE, here)
    return layer_svg(f'<image xlink:href="{here}" x="0" y="0" width="{S}" height="{S}"/>')


def take(key):
    if key.endswith("-plate"):
        groups = take(key[:-6])
        return [g if g[0] != "Nebula" else ("Nebula", plate(), False, None) for g in groups]
    pts, overs, crossings = knot()
    # The node nearest the upper right is the song that's playing; the centre stays plain (no haloed heart).
    gold_at = max(range(len(crossings)), key=lambda k: crossings[k][0] - crossings[k][1])
    plain = [p for p in crossings if math.hypot(p[0] - 512, p[1] - 512) > 40]
    gold_at = plain.index(crossings[gold_at]) if crossings[gold_at] in plain else 0
    if key == "glass-cord":
        body, _ = cords(pts, overs, [None], 0, 86, 14, lambda f: walk(WHEEL, f))
        groups = [("Nodes", nodes(plain, gold_at, 54), False, "plus-lighter"),
                  ("Cord", cut_layer(body), True, None),
                  ("Bloom", bloom(body, 12, 0.32), False, "plus-lighter"),
                  ("Nebula", nebula(LOBES), False, None)]
    elif key == "filaments":
        body, _ = cords(pts, overs, [r2.KEY_A[9], r2.GOLD, r2.KEY_A[11]], 30, 15, 18)
        groups = [("Nodes", nodes(plain, gold_at, 66), False, "plus-lighter"),
                  ("Cord", cut_layer(body), True, None),
                  ("Bloom", bloom(body, 10, 0.55), False, "plus-lighter"),
                  ("Nebula", nebula([(x, y, rx, ry, c, o * 1.25) for x, y, rx, ry, c, o in LOBES]), False, None)]
    else:  # tied-glass
        body, _ = cords(pts, overs, [r2.KEY_A[9], r2.KEY_A[10], r2.GOLD, r2.KEY_A[11], r2.KEY_A[12]], 16, 15, 12)
        groups = [("Cord", cut_layer(body), True, None),
                  ("Bloom", bloom(body, 10, 0.28), False, "plus-lighter"),
                  ("Nebula", nebula(LOBES), False, None)]
    return groups


def write_icon(key, groups):
    root = os.path.join(OUT, f"{key}.icon")
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(os.path.join(root, "Assets"))
    entries = []
    for name, svg_text, glass, blend in groups:
        image = f"{name.lower()}.png"
        png = os.path.join(OUT, "layers", f"{key}-{image}")
        r2.render(svg_text, png)
        shutil.copy(png, os.path.join(root, "Assets", image))
        lay = {"glass": glass, "image-name": image, "name": name}
        if blend:
            lay["blend-mode"] = blend
        entries.append({"layers": [lay], "shadow": {"kind": "neutral" if glass else "none", "opacity": 0.5 if glass else 0},
                        "translucency": {"enabled": False, "value": 0}})
    rgb = ",".join(f"{int(NIGHT[i:i + 2], 16) / 255:.5f}" for i in (1, 3, 5))
    with open(os.path.join(root, "icon.json"), "w") as f:
        json.dump({"fill": {"solid": f"srgb:{rgb},1.00000"}, "groups": entries,
                   "supported-platforms": {"squares": "shared"}}, f, indent=2, sort_keys=True)
        f.write("\n")
    return root


def export(icon, png, platform="iOS", rendition="Default", size=1024):
    subprocess.run([ICTOOL, icon, "--export-image", "--output-file", png, "--platform", platform, "--rendition",
                    rendition, "--width", str(size), "--height", str(size), "--scale", "1"], check=True,
                   capture_output=True)
    return png


TAKES = ["glass-cord", "glass-cord-plate", "filaments-plate", "tied-glass-plate"]


DOCS = os.path.join(ROOT, "docs", "design", "icon-round3")
SHEET_TAKES = [
    ("glass-cord-plate", "A. Glass cord (my pick)",
     "One bold cord of glass that walks the key wheel as it ties the fifth; a white-hot node where it crosses "
     "itself, gold for the song that's playing; the trailer's own nebula behind."),
    ("filaments-plate", "B. Filaments",
     "Nearest the sound figure: three fine strands that glow, brighter nodes, more light than glass."),
    ("tied-glass-plate", "C. Tied",
     "Nearest the tied fifth: the five-cord bundle in glass, the gold cord in the middle, no nodes."),
]


def wrap(text, chars):
    lines, line = [], ""
    for word in text.split():
        if line and len(line) + 1 + len(word) > chars:
            lines.append(line)
            line = word
        else:
            line = f"{line} {word}".strip()
    return lines + ([line] if line else [])


def sheet():
    font, m, big, gap = "Helvetica Neue", 80, 600, 70
    width = 2 * m + 3 * big + 2 * gap
    body = (f'<text x="{m}" y="{m + 50}" font-family="{font}" font-size="58" font-weight="700" fill="#FFF">'
            f'Icon: The Fifth, sounded</text>')
    intro = ("Between The Fifth, tied and the sound figure. The knot keeps its shape; from Chladni's sand it takes "
             "lines that glow, bright nodes where they cross and light in the cells. The cords are Liquid Glass, the "
             "nodes and bloom are light in their own layers, and the nebula is the trailer's, rendered in Blender. "
             "Rendered by Icon Composer; not yet the finished icon.")
    y = m + 104
    for line in wrap(intro, 150):
        body += f'<text x="{m}" y="{y}" font-family="{font}" font-size="28" fill="#B4BAC6">{line}</text>'
        y += 40
    top = y + 30
    lowest = 0
    for i, (key, title, note) in enumerate(SHEET_TAKES):
        x = m + i * (big + gap)
        body += f'<image xlink:href="{OUT}/{key}-Default.png" x="{x}" y="{top}" width="{big}" height="{big}"/>'
        for j, s in enumerate((128, 58)):
            body += (f'<image xlink:href="{OUT}/{key}-Default.png" x="{x + j * 160}" y="{top + big + 24 + (128 - s)}" '
                     f'width="{s}" height="{s}"/>')
        body += (f'<text x="{x + 250}" y="{top + big + 140}" font-family="{font}" font-size="22" fill="#7D8494">'
                 f'64 and 29pt</text>')
        yy = top + big + 210
        body += f'<text x="{x}" y="{yy}" font-family="{font}" font-size="40" font-weight="700" fill="#FFF">{title}</text>'
        yy += 48
        for line in wrap(note, 46):
            body += f'<text x="{x}" y="{yy}" font-family="{font}" font-size="27" fill="#E4E7EE">{line}</text>'
            yy += 38
        lowest = max(lowest, yy)
    y = lowest + 60
    body += (f'<text x="{m}" y="{y}" font-family="{font}" font-size="32" font-weight="700" fill="#FFF">'
             f'A in the system looks</text>')
    y += 30
    looks = [("Dark", "iOS dark"), ("ClearDark", "iOS clear"), ("TintedDark", "iOS tinted"), ("mac", "Mac")]
    small = (width - 2 * m - 3 * 40) // 4
    for i, (r, label) in enumerate(looks):
        x = m + i * (small + 40)
        name = f"glass-cord-plate-{r}.png"
        body += f'<image xlink:href="{OUT}/{name}" x="{x}" y="{y}" width="{small}" height="{small}"/>'
        body += (f'<text x="{x}" y="{y + small + 40}" font-family="{font}" font-size="26" fill="#B4BAC6">'
                 f'{label}</text>')
    height = y + small + 100
    src = os.path.join(OUT, "takes.svg")
    with open(src, "w") as f:
        f.write(f'<svg {r2.NS} width="{width}" height="{height}" viewBox="0 0 {width} {height}">'
                f'<rect width="{width}" height="{height}" fill="#0E1015"/>{body}</svg>')
    os.makedirs(DOCS, exist_ok=True)
    out = os.path.join(DOCS, "takes.png")
    subprocess.run(["rsvg-convert", "-o", out, src], check=True)
    return out


def main():
    if sys.argv[1:] == ["sheet"]:
        print("wrote", sheet())
        return
    keys = sys.argv[1:] or TAKES
    os.makedirs(OUT, exist_ok=True)
    for key in keys:
        icon = write_icon(key, take(key))
        for rendition in ("Default", "Dark", "ClearDark", "TintedDark"):
            export(icon, os.path.join(OUT, f"{key}-{rendition}.png"), rendition=rendition)
        export(icon, os.path.join(OUT, f"{key}-mac.png"), platform="macOS")
        print("rendered", key)


if __name__ == "__main__":
    main()
