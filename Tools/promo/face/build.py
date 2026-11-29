#!/usr/bin/env python3
"""Builds Starhop Display (OTF and WOFF2) from glyphs.py's drawings, for each style asked for.

Run with the face's own Python (fontTools, skia-pathops, brotli in a venv under build/):
    build/fontenv/bin/python Tools/promo/face/build.py [style ...]
Writes Tools/promo/face/fonts/StarhopDisplay-<Style>.otf and .woff2 (committed: the promo kit and the site use them).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import pathops
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.pens.recordingPen import RecordingPen
from fontTools.ttLib import TTFont

import glyphs as GL
from styles import STYLES
import spacing

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(HERE, "fonts")


def contours(path):
    """The path's contours as point lists (pathops output is lines and cubics; flattened here to on-curve points)."""
    out = []
    rec = RecordingPen()
    path.draw(rec)
    cur = []
    for op, args in rec.value:
        if op == "moveTo":
            cur = [("L", args[0])]
        elif op == "lineTo":
            cur.append(("L", args[0]))
        elif op == "curveTo":
            cur.append(("C", args))
        elif op == "qCurveTo":
            cur.append(("Q", args))
        elif op in ("closePath", "endPath"):
            if len(cur) > 2:
                out.append(cur)
            cur = []
    return out


def signed_area(c):
    pts = []
    for kind, a in c:
        pts.append(a if kind == "L" else a[-1])
    s = 0.0
    for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
        s += x0 * y1 - x1 * y0
    return s / 2, pts


def oriented(path):
    """Contours oriented as CFF wants (outer counterclockwise, counters clockwise), as (points, ...) records."""
    cs = contours(path)
    info = [signed_area(c) for c in cs]
    result = []
    for i, c in enumerate(cs):
        area, pts = info[i]
        # Depth: how many other contours contain a point of this one.
        px, py = pts[0]
        depth = 0
        for j, (a2, p2) in enumerate(info):
            if j != i and _inside(px, py, p2):
                depth += 1
        want_ccw = depth % 2 == 0
        if (area > 0) != want_ccw:
            c = _reverse(c)
        result.append(c)
    return result


def _inside(x, y, poly):
    inside = False
    n = len(poly)
    for k in range(n):
        x0, y0 = poly[k]
        x1, y1 = poly[(k + 1) % n]
        if (y0 > y) != (y1 > y):
            xi = x0 + (y - y0) * (x1 - x0) / (y1 - y0)
            if xi > x:
                inside = not inside
    return inside


def _reverse(c):
    # Rebuild as on-curve points in reverse; curves reversed with their controls.
    start = c[0][1]
    segs = []
    prev = start
    for kind, a in c[1:]:
        end = a if kind == "L" else a[-1]
        segs.append((kind, prev, a, end))
        prev = end
    segs.append(("L", prev, start, start))   # closing line
    out = [("L", start)]
    p = start
    for kind, s0, a, e in reversed(segs):
        if kind == "L":
            out.append(("L", s0))
        elif kind == "C":
            out.append(("C", (a[1], a[0], s0)))
        else:
            out.append(("Q", tuple(reversed(a[:-1])) + (s0,)))
    # drop the duplicate start at the end
    if out[-1][0] == "L" and out[-1][1] == start:
        out.pop()
    return out


def draw(contours_, pen, dx=0):
    for c in contours_:
        pen.moveTo((c[0][1][0] + dx, c[0][1][1]))
        for kind, a in c[1:]:
            if kind == "L":
                pen.lineTo((a[0] + dx, a[1]))
            elif kind == "C":
                pen.curveTo(*[(q[0] + dx, q[1]) for q in a])
            else:
                pen.qCurveTo(*[(q[0] + dx, q[1]) for q in a])
        pen.closePath()


def build(style_name):
    st = STYLES[style_name]
    drawn = GL.all_glyphs(st)                       # {name: (unicode, path)}
    metrics = spacing.space(drawn, st)              # {name: (advance, lsb)} with paths shifted
    order = [".notdef", "space"] + [n for n in drawn if n != "space"]
    fb = FontBuilder(1000, isTTF=False)
    fb.setupGlyphOrder(order)
    cmap = {32: "space"}
    for n, (u, _) in drawn.items():
        if u is not None:
            cmap[u] = n
    fb.setupCharacterMap(cmap)
    charstrings, hmtx = {}, {}
    for n in order:
        if n == ".notdef":
            pen = T2CharStringPen(500, None)
            pen.moveTo((50, 0)); pen.lineTo((450, 0)); pen.lineTo((450, 700)); pen.lineTo((50, 700)); pen.closePath()
            pen.moveTo((100, 50)); pen.lineTo((100, 650)); pen.lineTo((400, 650)); pen.lineTo((400, 50)); pen.closePath()
            charstrings[n] = pen.getCharString()
            hmtx[n] = (500, 50)
            continue
        if n == "space":
            pen = T2CharStringPen(spacing.SPACE, None)
            charstrings[n] = pen.getCharString()
            hmtx[n] = (spacing.SPACE, 0)
            continue
        adv, dx, path = metrics[n]
        pen = T2CharStringPen(adv, None)
        cs = oriented(path)
        draw(cs, pen, dx)
        charstrings[n] = pen.getCharString()
        b = path.bounds
        hmtx[n] = (adv, int(round(b[0] + dx)) if b else 0)
    family = "Starhop Display"
    sub = st.label
    ps = "StarhopDisplay-" + st.label.replace(" ", "")
    fb.setupCFF(ps, {"FullName": f"{family} {sub}", "FamilyName": family, "Weight": "Semibold"}, charstrings, {})
    fb.setupHorizontalMetrics(hmtx)
    fb.setupHorizontalHeader(ascent=900, descent=-260)
    fb.setupNameTable({"familyName": family, "styleName": sub, "uniqueFontIdentifier": ps + "-0.1",
                       "fullName": f"{family} {sub}", "psName": ps, "version": "Version 0.1",
                       "copyright": "Copyright 2026 Nicholas Christoforakis. Drawn for Starhop."})
    fb.setupOS2(sTypoAscender=900, sTypoDescender=-260, sTypoLineGap=0, usWinAscent=950, usWinDescent=300,
                sxHeight=GL.X, sCapHeight=GL.C, usWeightClass=600, achVendID="STHP", fsType=0)
    fb.setupPost()
    fea = spacing.kerning_fea(drawn, metrics, st)
    if fea:
        fb.addOpenTypeFeatures(fea)
    os.makedirs(OUT, exist_ok=True)
    otf = os.path.join(OUT, ps + ".otf")
    fb.save(otf)
    f = TTFont(otf)
    f.flavor = "woff2"
    f.save(os.path.join(OUT, ps + ".woff2"))
    print("built", otf, len(order), "glyphs")
    return otf


if __name__ == "__main__":
    names = sys.argv[1:] or list(STYLES)
    for n in names:
        build(n)
