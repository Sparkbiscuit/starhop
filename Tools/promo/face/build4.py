#!/usr/bin/env python3
"""Builds round 4's directions (r4.py's Specs) as OTFs for the comparison sheet:
    Tools/promo/face/build.sh --r4 [spec ...]
Writes Tools/promo/face/fonts/r4/StarhopR4-<Name>.otf.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.t2CharStringPen import T2CharStringPen

import r4
from build import oriented, draw
from spacing import profile

OUT = os.path.join(HERE, "fonts", "r4")
SPACE = 230


def _inside(path, top, depth):
    b = path.bounds
    prof = profile(path, 0, top)
    li = ri = 0.0
    for y, l, r in prof:
        li += min((l - b[0]) if l is not None else depth, depth)
        ri += min((b[2] - r) if r is not None else depth, depth)
    return li / len(prof), ri / len(prof)


def space(sp, drawn):
    """Area spacing against n (lowercase) and H (capitals), then the Spec's hand corrections."""
    tl = {}
    for kind, ref, sb, top, depth in (("lower", "n", sp.sb, sp.X, 72), ("upper", "H", sp.csb, sp.C, 88)):
        li, _ = _inside(drawn[ref][1], top, depth)
        tl[kind] = (sb + li, top, depth)
    out = {}
    adj = getattr(sp, "adjust", {})
    for n, (u, path) in drawn.items():
        b = path.bounds
        if len(n) == 1 and n.isalpha():
            t, top, depth = tl["lower" if n.islower() else "upper"]
            li, ri = _inside(path, top, depth)
            lsb, rsb = t - li, t - ri
        else:
            lsb, rsb = {"period": (50, 50), "comma": (44, 50)}.get(n, (40, 40))
        a = adj.get(n, (0, 0))
        lsb, rsb = lsb + a[0], rsb + a[1]
        out[n] = (int(round(b[2] - b[0] + lsb + rsb)), lsb - b[0], path)
    return out


KERN = [("Y", list("aceosdgq"), -70), ("Y", list("mnprtuvwxyz"), -44), ("Y", ["comma", "period"], -80),
        ("r", ["comma", "period"], -50), ("y", ["comma", "period"], -40), ("v", ["comma", "period"], -40),
        ("S", ["t"], -6)]


def build(key):
    sp = r4.SPECS[key]
    drawn = r4.glyphs(sp)
    metrics = space(sp, drawn)
    order = [".notdef", "space"] + list(drawn)
    fb = FontBuilder(1000, isTTF=False)
    fb.setupGlyphOrder(order)
    cmap = {32: "space"}
    for n, (u, _) in drawn.items():
        cmap[u] = n
    fb.setupCharacterMap(cmap)
    cs, hmtx = {}, {}
    for n in order:
        if n == ".notdef":
            pen = T2CharStringPen(500, None)
            pen.moveTo((50, 0)); pen.lineTo((450, 0)); pen.lineTo((450, 700)); pen.lineTo((50, 700)); pen.closePath()
            cs[n] = pen.getCharString(); hmtx[n] = (500, 50)
            continue
        if n == "space":
            cs[n] = T2CharStringPen(SPACE, None).getCharString(); hmtx[n] = (SPACE, 0)
            continue
        adv, dx, path = metrics[n]
        pen = T2CharStringPen(adv, None)
        draw(oriented(path), pen, dx)
        cs[n] = pen.getCharString()
        b = path.bounds
        hmtx[n] = (adv, int(round(b[0] + dx)))
    family = "Starhop R4 " + sp.name
    ps = "StarhopR4-" + sp.name
    fb.setupCFF(ps, {"FullName": family, "FamilyName": family, "Weight": "Semibold"}, cs, {})
    fb.setupHorizontalMetrics(hmtx)
    fb.setupHorizontalHeader(ascent=920, descent=-280)
    fb.setupNameTable({"familyName": family, "styleName": "Regular", "uniqueFontIdentifier": ps + "-0.4",
                       "fullName": family, "psName": ps, "version": "Version 0.4",
                       "copyright": "Copyright 2026 Nicholas Christoforakis. Drawn for Starhop."})
    fb.setupOS2(sTypoAscender=920, sTypoDescender=-280, sTypoLineGap=0, usWinAscent=980, usWinDescent=320,
                sxHeight=sp.X, sCapHeight=sp.C, usWeightClass=600, achVendID="STHP", fsType=0)
    fb.setupPost()
    lines = []
    for l, rs, v in KERN + getattr(sp, "kern", []):
        for r in rs:
            if l in drawn and r in drawn:
                lines.append(f"    pos {l} {r} {v};")
    fb.addOpenTypeFeatures("feature kern {\n" + "\n".join(lines) + "\n} kern;\n")
    os.makedirs(OUT, exist_ok=True)
    otf = os.path.join(OUT, ps + ".otf")
    fb.save(otf)
    print("built", otf)
    return otf


if __name__ == "__main__":
    for k in sys.argv[1:] or list(r4.SPECS):
        build(k)
