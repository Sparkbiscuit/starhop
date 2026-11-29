#!/usr/bin/env python3
"""Builds round 4's directions (r4.py's Specs), round 5's refinements (r5.py's) and round 6's face (r6.py's) as OTFs
for the comparison sheets:
    Tools/promo/face/build.sh --r4 [spec ...]
    Tools/promo/face/build.sh --r5 [spec ...]
    Tools/promo/face/build.sh --r6 [spec ...]
Writes Tools/promo/face/fonts/r<round>/StarhopR<round>-<Name>.otf.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.t2CharStringPen import T2CharStringPen

import r4
import r5
import r6
from build import oriented, draw
from spacing import profile

SPACE = 230


def _inside(path, top, depth, band=False):
    """Each side's average white inside the zone, out to depth. band: measured from the ink inside the zone, not the
    glyph's whole bounds, so a tail below it (the j's) hangs out under its neighbour instead of pushing it away."""
    b = path.bounds
    prof = profile(path, 0, top)
    l0, r0 = b[0], b[2]
    if band:
        l0 = min(l for _, l, _ in prof if l is not None)
        r0 = max(r for _, _, r in prof if r is not None)
    li = ri = 0.0
    for y, l, r in prof:
        li += min((l - l0) if l is not None else depth, depth)
        ri += min((r0 - r) if r is not None else depth, depth)
    return li / len(prof), ri / len(prof), l0, r0


def space(sp, drawn):
    """Area spacing against n (lowercase) and H (capitals), then the Spec's hand corrections. From round 5 the sides
    are measured from the ink inside the zone (`_inside`'s band); from round 6 no letter's ink inside the zone comes
    nearer its edge than the Spec's floor."""
    band = sp.rnd >= 5
    tl = {}
    for kind, ref, sb, top, depth in (("lower", "n", sp.sb, sp.X, 72), ("upper", "H", sp.csb, sp.C, 88)):
        li = _inside(drawn[ref][1], top, depth, band)[0]
        tl[kind] = (sb + li, top, depth)
    out = {}
    adj = getattr(sp, "adjust", {})
    for n, (u, path) in drawn.items():
        b = path.bounds
        l0, r0 = b[0], b[2]
        figure = n in getattr(sp, "figures", ())
        if (len(n) == 1 and n.isalpha()) or figure:
            t, top, depth = tl["lower" if n.islower() and not figure else "upper"]
            li, ri, l0, r0 = _inside(path, top, depth, band)
            lsb, rsb = t - li, t - ri
            floor = getattr(sp, "fig_floor", None) if figure else None
            floor = sp.floor if floor is None else floor
            if floor is not None:
                # Open shapes (v, w, x, y, the s, the c) get little side from area alone: none comes nearer its
                # edge than this. Figures (the face's) have a floor of their own: open ones (2, 4, 7) sit among
                # rounds and stems in a number and want more room than a letter does among letters.
                lsb, rsb = max(lsb, floor), max(rsb, floor)
        else:
            sides = {"period": (50, 50), "comma": (44, 50)}
            sides.update(getattr(sp, "sides", {}))
            lsb, rsb = sides.get(n, (40, 40))
        a = adj.get(n, (0, 0))
        lsb, rsb = lsb + a[0], rsb + a[1]
        out[n] = (int(round(r0 - l0 + lsb + rsb)), lsb - l0, path)
    return out


KERN = [("Y", list("aceosdgq"), -70), ("Y", list("mnprtuvwxyz"), -44), ("Y", ["comma", "period"], -80),
        ("r", ["comma", "period"], -50), ("y", ["comma", "period"], -40), ("v", ["comma", "period"], -40),
        ("S", ["t"], -6)]


def build(key, specs=r4.SPECS, glyph_fn=None, family=None, ps=None, out=None, style="Regular", version=None):
    """One Spec to an OTF. The rounds' sheets take the defaults; the finished face (full.py) names its own."""
    sp = specs[key]
    out = out or os.path.join(HERE, "fonts", f"r{sp.rnd}")
    drawn = (glyph_fn or r4.glyphs)(sp)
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
    family = family or f"Starhop R{sp.rnd} " + sp.name
    ps = ps or f"StarhopR{sp.rnd}-" + sp.name
    version = version or f"0.{sp.rnd}"
    fb.setupCFF(ps, {"FullName": family, "FamilyName": family, "Weight": "Semibold"}, cs, {})
    fb.setupHorizontalMetrics(hmtx)
    fb.setupHorizontalHeader(ascent=920, descent=-280)
    fb.setupNameTable({"familyName": family, "styleName": style, "uniqueFontIdentifier": ps + f"-{version}",
                       "fullName": family if style == "Regular" else f"{family} {style}", "psName": ps,
                       "version": f"Version {version}",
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
    os.makedirs(out, exist_ok=True)
    otf = os.path.join(out, ps + ".otf")
    fb.save(otf)
    print("built", otf)
    return otf


if __name__ == "__main__":
    args = sys.argv[1:]
    specs = r4.SPECS
    if args[:1] in (["--r5"], ["--r6"]):
        args, specs = args[1:], {"--r5": r5.SPECS, "--r6": r6.SPECS}[args[0]]
    for k in args or list(specs):
        build(k, specs)
