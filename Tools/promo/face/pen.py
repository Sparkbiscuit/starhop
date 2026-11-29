"""The pen Starhop Display is drawn with: a nib swept along each stroke's centreline.

Every stroke in every letter takes its width from one rule, so the letters agree with each other: a stroke moving
up or down is thick (the stem), one moving sideways is thin (the hairline), and everything between follows the
nib's ellipse, which gives New York's vertical stress in a sans's shapes. On top of that rule a stroke may taper
(a join thinning into a stem), flare (a free end widening a little, the face's serif cue) or end in a cut at a
given angle. Strokes are unioned into clean outlines with skia-pathops.

Drawn from nothing: no outline of any other font is traced, edited or interpolated.
"""
import math
import pathops

STEP = 5.0          # centreline sampling, font units (a chord of 5 units on a 100-unit radius strays 0.03 units)
NIB_N = 40   # points on the nib's ellipse
_NIB = [(math.cos(2 * math.pi * k / NIB_N), math.sin(2 * math.pi * k / NIB_N)) for k in range(NIB_N)]


# --- Centrelines ---------------------------------------------------------------------------------------------------

def _dist(a, b):
    return math.hypot(b[0] - a[0], b[1] - a[1])


def resample(pts, step=STEP):
    """The polyline at even arc-length steps, ends kept."""
    out = [pts[0]]
    acc = 0.0
    for a, b in zip(pts, pts[1:]):
        d = _dist(a, b)
        if d == 0:
            continue
        t = 0.0
        while acc + (d - t) >= step:
            t += step - acc
            acc = 0.0
            out.append((a[0] + (b[0] - a[0]) * t / d, a[1] + (b[1] - a[1]) * t / d))
        acc += d - t
    if _dist(out[-1], pts[-1]) > 0.5:
        out.append(pts[-1])
    else:
        out[-1] = pts[-1]
    return out


def line(p0, p1):
    return [p0, p1]


def cubic(p0, p1, p2, p3, n=120):
    pts = []
    for i in range(n + 1):
        t = i / n
        m = 1 - t
        pts.append((m ** 3 * p0[0] + 3 * m * m * t * p1[0] + 3 * m * t * t * p2[0] + t ** 3 * p3[0],
                    m ** 3 * p0[1] + 3 * m * m * t * p1[1] + 3 * m * t * t * p2[1] + t ** 3 * p3[1]))
    return pts


def sarc(cx, cy, rx, ry, a0, a1, e=2.3, n=None):
    """A superellipse arc (|x/rx|^e + |y/ry|^e = 1) from angle a0 to a1 in degrees, counterclockwise if a1 > a0."""
    n = n or max(24, int(abs(a1 - a0) * 3))
    pts = []
    for i in range(n + 1):
        t = math.radians(a0 + (a1 - a0) * i / n)
        c, s = math.cos(t), math.sin(t)
        pts.append((cx + rx * math.copysign(abs(c) ** (2 / e), c), cy + ry * math.copysign(abs(s) ** (2 / e), s)))
    return pts


def chain(*parts):
    out = []
    for p in parts:
        if out and _dist(out[-1], p[0]) < 0.5:
            out.extend(p[1:])
        else:
            out.extend(p)
    return out


# --- Strokes -------------------------------------------------------------------------------------------------------

class Stroke:
    """A centreline and how it's inked.

    v, h: the nib's thick and thin widths (moving vertically, moving horizontally). width: a fixed width instead.
    taper0/taper1: (factor, length) a join thinning to factor at the start/end. flare0/flare1: (factor, length) a
    free end widening to factor. cut0/cut1: the end cut along a line at this angle (degrees from horizontal) instead
    of square to the stroke. closed: a loop (the o's ring)."""

    def __init__(self, pts, v, h, width=None, taper0=None, taper1=None, flare0=None, flare1=None,
                 cut0=None, cut1=None, closed=False, ext=60.0):
        self.pts, self.v, self.h, self.width = pts, v, h, width
        self.taper0, self.taper1, self.flare0, self.flare1 = taper0, taper1, flare0, flare1
        self.cut0, self.cut1, self.closed, self.ext = cut0, cut1, closed, ext

    def nib(self, tx, ty):
        if self.width is not None:
            return self.width
        # The nib's ellipse: thick moving vertically (ty), thin moving sideways (tx).
        return math.hypot(self.v * ty, self.h * tx)

    def outline(self):
        pts = self.pts
        if self.closed and _dist(pts[0], pts[-1]) > 0.5:
            pts = pts + [pts[0]]
        pts = resample(pts)
        n = len(pts)
        # Tangents (central differences).
        tans = []
        for i in range(n):
            if self.closed:
                a, b = pts[(i - 1) % (n - 1)], pts[(i + 1) % (n - 1)] if i < n - 1 else pts[1]
            else:
                a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
            d = _dist(a, b) or 1.0
            tans.append(((b[0] - a[0]) / d, (b[1] - a[1]) / d))
        # Arc length.
        s = [0.0]
        for a, b in zip(pts, pts[1:]):
            s.append(s[-1] + _dist(a, b))
        total = s[-1]
        ext = self.ext
        # Extend the ends straight on, so a cut has something to cut (only where there's a cut).
        # The more oblique the cut, the further the stroke's inside edge runs before it meets the cut line.
        def reach_for(cut, t):
            if cut is None:
                return 0
            a = math.radians(cut)
            sin_t = abs(math.cos(a) * t[1] - math.sin(a) * t[0])
            half = (self.width if self.width is not None else max(self.v, self.h)) / 2
            return min(320.0, max(ext, half * math.sqrt(max(1 - sin_t * sin_t, 0)) / max(sin_t, 0.2) + 40))
        e0 = 0 if self.closed else reach_for(self.cut0, tans[0])
        e1 = 0 if self.closed else reach_for(self.cut1, tans[-1])
        sec = []   # (point, tangent, width)
        # Extensions continue the curve (its turning per step held), so a cut lands on a smooth edge.
        def extend(i0, i1, sign, n_steps):
            a0 = math.atan2(tans[i0][1], tans[i0][0])
            a1 = math.atan2(tans[i1][1], tans[i1][0])
            da = 0.0   # straight on: a curling extension rose past the cut's reach and left a facet
            p = pts[i1]
            a = a1
            if sign < 0:
                da = -da
            out = []
            for k in range(1, n_steps + 1):
                a += da
                p = (p[0] + sign * STEP * math.cos(a), p[1] + sign * STEP * math.sin(a))
                out.append((p, (math.cos(a), math.sin(a))))
            return out
        if e0:
            for (p, t) in reversed(extend(1, 0, -1, int(e0 // STEP))):
                sec.append((p, t, self._f(0, total)))
        for i in range(n):
            sec.append((pts[i], tans[i], self._f(s[i], total)))
        if e1:
            for (p, t) in extend(n - 2, n - 1, 1, int(e1 // STEP)):
                sec.append((p, t, self._f(total, total)))
        pieces = []
        prev = None
        if self.width is not None:
            # A fixed width (a bar, a bracket): a true offset, the width square across the stroke.
            for (p, (tx, ty), f) in sec:
                w = self.width * f
                nx, ny = -ty, tx
                cur = [(p[0] + nx * w / 2, p[1] + ny * w / 2), (p[0] - nx * w / 2, p[1] - ny * w / 2)]
                if prev is not None:
                    pieces.append(_hull(prev + cur))
                prev = cur
            reach = self.width * max(f for (_, _, f) in sec) / 2 + 20
        else:
            # The nib is a real ellipse, V wide and H tall, swept along the centreline (the hull of each pair of
            # consecutive nib positions, unioned). Across a straight stroke that's hypot(V*ty, H*tx), as before; on
            # a tight curve it gives the true envelope, where a width laid square across the curve bumped the
            # inside edge (a's counter, s's spine, every terminal).
            for (p, t, f) in sec:
                a, b = self.v / 2 * f, self.h / 2 * f
                cur = [(p[0] + a * c, p[1] + b * sn) for (c, sn) in _NIB]
                if prev is not None:
                    pieces.append(_hull(prev + cur))
                prev = cur

            reach = max(self.v, self.h) * max(f for (_, _, f) in sec) / 2 + 20
        # The extensions' own swept area, so a cut takes all of what lies past its line however far it runs.
        k0, k1 = int(e0 // STEP), int(e1 // STEP)
        ext0 = union_polys(pieces[:k0 + 1]) if k0 else None
        ext1 = union_polys(pieces[len(pieces) - k1 - 1:]) if k1 else None
        path = union_polys(pieces)
        if not self.closed:
            w0 = self.nib(*sec[int(e0 // STEP)][1]) * sec[int(e0 // STEP)][2] if self.width is None else self.width
            w1 = self.nib(*sec[-1][1]) * sec[-1][2] if self.width is None else self.width
            # Each end is cut along its own angle, or, for the elliptical nib, square across the stroke to take off
            # the rounded cap it leaves (a box just the cap's size, so a letter that wraps round under its own
            # end, like e, keeps its terminal).
            if self.cut0 is not None:
                path = _cut(path, pts[0], tans[0], self.cut0, keep_forward=True, w=w0, ext=e0, reach=e0 + reach, extra=ext0)
            elif self.width is None:
                path = self._square(path, pts[0], tans[0], sec[0][2], start=True)
            if self.cut1 is not None:
                path = _cut(path, pts[-1], tans[-1], self.cut1, keep_forward=False, w=w1, ext=e1, reach=e1 + reach, extra=ext1)
            elif self.width is None:
                path = self._square(path, pts[-1], tans[-1], sec[-1][2], start=False)
        return path

    def _square(self, path, p, tan, f, start):
        ux, uy = (-tan[0], -tan[1]) if start else tan          # the way the end points
        nx, ny = -uy, ux
        a, b = self.v / 2 * f, self.h / 2 * f
        half = math.hypot(a * nx, b * ny) + 6                    # the cap's half-width, across the stroke
        depth = math.hypot(a * ux, b * uy) + 6                   # how far the cap stands out past the end
        box_ = [(p[0] - nx * half, p[1] - ny * half), (p[0] + nx * half, p[1] + ny * half),
                (p[0] + nx * half + ux * depth, p[1] + ny * half + uy * depth),
                (p[0] - nx * half + ux * depth, p[1] - ny * half + uy * depth)]
        return pathops.op(path, poly_path(box_), pathops.PathOp.DIFFERENCE)

    def _f(self, si, total):
        """The width factor at arc length si: a join's taper, a free end's flare."""
        f = 1.0
        if self.taper0 and si < self.taper0[1]:
            t, L = self.taper0
            f *= t + (1 - t) * _smooth(si / L)
        if self.taper1 and total - si < self.taper1[1]:
            t, L = self.taper1
            f *= t + (1 - t) * _smooth((total - si) / L)
        if self.flare0 and si < self.flare0[1]:
            t, L = self.flare0
            f *= 1 + (t - 1) * (1 - si / L) ** 2
        if self.flare1 and total - si < self.flare1[1]:
            t, L = self.flare1
            f *= 1 + (t - 1) * (1 - (total - si) / L) ** 2
        return f

def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def _hull(ps):
    ps = sorted(set((round(x, 4), round(y, 4)) for x, y in ps))
    if len(ps) < 3:
        return ps

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower, upper = [], []
    for p in ps:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(ps):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def poly_path(poly):
    p = pathops.Path()
    p.moveTo(*poly[0])
    for q in poly[1:]:
        p.lineTo(*q)
    p.close()
    return p


def union_paths(paths):
    """The union of filled shapes, each taken on its own (a plain pathops.union sums winding, so a clockwise shape
    would cancel a counter-clockwise one where they overlap)."""
    ob = pathops.OpBuilder()
    for q in paths:
        ob.add(q, pathops.PathOp.UNION)
    return ob.resolve()


def union_polys(polys):
    return union_paths([poly_path(q) for q in polys if len(q) >= 3])


def halfplane(p, angle_deg, toward, size=5000):
    """A big polygon: the half of the plane on `toward`'s side of the line through p at angle_deg."""
    a = math.radians(angle_deg)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    if (toward[0] - p[0]) * nx + (toward[1] - p[1]) * ny < 0:
        nx, ny = -nx, -ny
    A = (p[0] - dx * size, p[1] - dy * size)
    B = (p[0] + dx * size, p[1] + dy * size)
    return [A, B, (B[0] + nx * size, B[1] + ny * size), (A[0] + nx * size, A[1] + ny * size)]


def _cut(path, p, tan, angle, keep_forward, w=150.0, ext=60.0, reach=None, extra=None):
    """Trims what lies beyond the line through p at `angle`, on the stroke's outward side, only near p (a letter
    that wraps round, like c or s, keeps its body on the far side of the line). The trim reaches past the stroke's
    edges however slanted the cut, and past the extension."""
    a = math.radians(angle)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    out = (-tan[0], -tan[1]) if keep_forward else tan      # the direction the end points
    if out[0] * nx + out[1] * ny < 0:
        nx, ny = -nx, -ny
    # How far the stroke's edges reach along the cut line: half the width over the cosine of the slant.
    cos_d = abs(dx * tan[1] - dy * tan[0]) or 1.0
    L = (w / 2) / max(cos_d, 0.3) + 30
    R = reach if reach is not None else ext + w / 2 + 20
    box_ = [(p[0] - dx * L, p[1] - dy * L), (p[0] + dx * L, p[1] + dy * L),
            (p[0] + dx * L + nx * R, p[1] + dy * L + ny * R), (p[0] - dx * L + nx * R, p[1] - dy * L + ny * R)]
    region = poly_path(box_)
    if extra is not None:
        # And whatever of the extension lies past the line, wherever it has run to.
        beyond = pathops.op(extra, poly_path(halfplane(p, angle, (p[0] + nx, p[1] + ny))), pathops.PathOp.INTERSECTION)
        region = union_paths([region, beyond])
    return pathops.op(path, region, pathops.PathOp.DIFFERENCE)


def clip(path, poly):
    return pathops.op(path, poly_path(poly), pathops.PathOp.INTERSECTION)


def subtract(path, other):
    return pathops.op(path, other, pathops.PathOp.DIFFERENCE)


def ellipse(cx, cy, rx, ry, e=2.0, n=180):
    return poly_path(sarc(cx, cy, rx, ry, 0, 360, e=e, n=n)[:-1])
