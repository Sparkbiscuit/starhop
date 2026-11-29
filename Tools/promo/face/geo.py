"""Contour construction for round 4: letters built from exact shapes (superellipse rings, rectangles, polygons)
combined with boolean operations, rather than a nib swept along a centreline.

A round is the space between an outer and an inner superellipse, so its thickness at every angle follows from two
numbers (the side's and the top's), the same in every letter. A stem is a rectangle (or, for a carved face, a
rectangle whose sides curve in). Joins thin because a bowl's outer curve leaves the stem inside it, not at its
edge. Terminals are cut by half-planes along one rule per face.

Drawn from nothing: no outline of any other font is traced, edited or interpolated.
"""
import math
import pathops
from pen import poly_path, union_paths, sarc, halfplane, Stroke, line, cubic, chain

N_ROUND = 360


def se(cx, cy, rx, ry, e=2.0, n=N_ROUND):
    """A closed superellipse."""
    return poly_path(sarc(cx, cy, rx, ry, 0, 360, e=e, n=n)[:-1])


def rect(x0, y0, x1, y1):
    return poly_path([(x0, y0), (x1, y0), (x1, y1), (x0, y1)])


def poly(pts):
    return poly_path(pts)


def fix(p):
    """Outer contours counterclockwise, counters clockwise: an OpBuilder union can hand back a counter wound the
    same way as its outline, which the next operation would read as filled."""
    return pathops.simplify(p, fix_winding=True)


def U(*paths):
    """The union, one shape at a time (an OpBuilder union over shapes with counters can drop a counter or leave
    touching pieces unmerged)."""
    ps = [fix(p) for p in paths if p is not None]
    if not ps:
        return pathops.Path()
    out = ps[0]
    for q in ps[1:]:
        out = fix(pathops.op(out, q, pathops.PathOp.UNION))
    return out


def D(a, *bs):
    a = fix(a)
    for b in bs:
        a = fix(pathops.op(a, fix(b), pathops.PathOp.DIFFERENCE))
    return a


def I(a, b):
    return fix(pathops.op(fix(a), fix(b), pathops.PathOp.INTERSECTION))


def above(y, x0=-2000, x1=4000):
    return rect(x0, y, x1, 4000)


def below(y, x0=-2000, x1=4000):
    return rect(x0, -4000, x1, y)


def right_of(x):
    return rect(x, -4000, 6000, 4000)


def left_of(x):
    return rect(-6000, -4000, x, 4000)


def hp(p, angle, toward):
    """The half-plane on `toward`'s side of the line through p at angle (degrees from horizontal)."""
    return poly_path(halfplane(p, angle, toward))


def ray_cut(cx, cy, angle, side_toward):
    """The half-plane past the line from the centre (cx, cy) along `angle`: used to cut a round's terminal square
    across its stroke (on a ring, a radius is square to the stroke)."""
    return hp((cx, cy), angle, side_toward)


def ring(cx, cy, rx, ry, tv, th, e=2.0, ei=None, dx_in=0.0, dy_in=0.0):
    """The band between an outer superellipse and an inner one tv narrower each side and th shorter top and
    bottom. dx_in, dy_in shift the inner (an off-centre counter thins one side)."""
    return D(se(cx, cy, rx, ry, e), se(cx + dx_in, cy + dy_in, rx - tv, ry - th, ei or e))


def pt_on(cx, cy, rx, ry, deg, e=2.0):
    t = math.radians(deg)
    c, s = math.cos(t), math.sin(t)
    return (cx + rx * math.copysign(abs(c) ** (2 / e), c), cy + ry * math.copysign(abs(s) ** (2 / e), s))


def stroke(pts, v, h, **kw):
    return Stroke(pts, v, h, **kw).outline()


def drop_specks(p, area=600):
    cs = list(p.contours)
    keep = [c for c in cs if abs(c.area) >= area]
    if len(keep) == len(cs):
        return p
    q = pathops.Path()
    pen = q.getPen()
    for c in keep:
        c.draw(pen)
    return fix(q)


def flared_stem(x0, x1, y0, y1, waist=0.0, n=40, flare_top=True, flare_bottom=True):
    """A stem from y0 to y1 whose sides curve in by `waist` units at the middle (a carved stem: widest at its ends).
    flare_top/flare_bottom False keep that end straight (a join)."""
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        y = y0 + (y1 - y0) * t
        # The waist: a parabola, deepest at the middle; an unflared end holds the waist from the middle out.
        u = 2 * t - 1
        if (u < 0 and not flare_bottom) or (u > 0 and not flare_top):
            u = 0
        d = waist * (1 - u * u)
        left.append((x0 + d, y))
        right.append((x1 - d, y))
    return poly_path(left + list(reversed(right)))


def remap(p, f):
    """The path with every point passed through f (a mirror, a rotation), re-resolved as a union."""
    from fontTools.pens.recordingPen import RecordingPen
    rec = RecordingPen()
    p.draw(rec)
    q = pathops.Path()
    pen = q.getPen()
    for op, args in rec.value:
        getattr(pen, op)(*[f(a) for a in args])
    return fix(q)


def mirror(p, w):
    return remap(p, lambda a: (w - a[0], a[1]))


def rot180(p, w, h):
    return remap(p, lambda a: (w - a[0], h - a[1]))


def flipv(p, h):
    return remap(p, lambda a: (a[0], h - a[1]))


def sector(cx, cy, a0, a1, R=3000, n=24):
    """The wedge between the rays from (cx, cy) at a0 and a1 degrees (counterclockwise from a0 to a1)."""
    pts = [(cx, cy)]
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        pts.append((cx + R * math.cos(a), cy + R * math.sin(a)))
    return poly_path(pts)


def diag(top, bot, wh):
    """A straight diagonal with horizontal ends: centres `top` and `bot`, wh wide measured horizontally."""
    (xt, yt), (xb, yb) = top, bot
    return poly_path([(xt - wh / 2, yt), (xt + wh / 2, yt), (xb + wh / 2, yb), (xb - wh / 2, yb)])


def wh_for(t, top, bot):
    """The horizontal width that gives a diagonal from top to bot a thickness t square across it."""
    dx, dy = bot[0] - top[0], bot[1] - top[1]
    L = math.hypot(dx, dy)
    return t * L / abs(dy)


def bowl(x_free, xs, side, cy, ry, tv, th, stem_w, kappa=36, into=0.5, e=2.0, ei=None):
    """A round meeting a stem, the shape of b, d, p, q and (cut in half) n's arch.

    side 'R': the stem is to the right, its inner edge at xs; the bowl's free side reaches x_free on the left.
    side 'L': the stem is to the left, its inner edge at xs; the free side reaches x_free on the right.
    The outer curve runs `into` of the stem's width inside it, so it leaves the stem through its edge, not at it;
    the counter runs kappa past the stem's edge and is cut flat by it. Both thin the join."""
    if side == "R":
        xo1 = xs + into * stem_w
        outer = se((x_free + xo1) / 2, cy, (xo1 - x_free) / 2, ry, e)
        xi0, xi1 = x_free + tv, xs + kappa
        counter = I(se((xi0 + xi1) / 2, cy, (xi1 - xi0) / 2, ry - th, ei or e), left_of(xs))
    else:
        xo0 = xs - into * stem_w
        outer = se((x_free + xo0) / 2, cy, (x_free - xo0) / 2, ry, e)
        xi0, xi1 = xs - kappa, x_free - tv
        counter = I(se((xi0 + xi1) / 2, cy, (xi1 - xi0) / 2, ry - th, ei or e), right_of(xs))
    return D(outer, counter)
