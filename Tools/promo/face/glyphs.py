"""Starhop Display's letters, each as strokes for pen.py's nib. Coordinates in font units (1000 to the em), ink from
x = 0; spacing.py sets the sidebearings. Proportions were judged against SF Pro Display and New York by eye and by a
few measured ratios (x-height to cap height, stem to cap height, widths); nothing of either outline is used.
"""
from pen import Stroke, line, cubic, sarc, chain, union_paths, poly_path, clip, ellipse, subtract
import pathops


class Style:
    """One cut of the face. The skeletons are shared; the style sets the nib and how the free ends finish."""

    def __init__(self, name, V=134, H=88, CV=144, CH=94, flare=None, wedge=None, curl=None, e=2.3):
        self.name, self.V, self.H, self.CV, self.CH = name, V, H, CV, CH
        self.flare = flare      # (factor, length): free stem ends widen
        self.wedge = wedge      # (width, height): small wedge spurs at stem feet and heads
        self.curl = curl        # (factor, length): curved terminals widen (c, e, s, a, r, f, j, y)
        self.e = e              # the rounds' superellipse exponent


X, C, ASC, DESC = 510, 700, 735, -205
OS, OA = 11, 7          # overshoot: rounds, arch tops


class G:
    """A glyph under construction."""

    def __init__(self, st, caps=False):
        self.st = st
        self.V = st.CV if caps else st.V
        self.H = st.CH if caps else st.H
        self.paths = []
        self.clips = []
        self.cuts = []

    def stroke(self, pts, **kw):
        self.paths.append(Stroke(pts, self.V, self.H, **kw).outline())

    def stem(self, x, y0, y1, free0=True, free1=True, foot=True, head=True, w=None, **kw):
        """A vertical stem from y0 up to y1. Free ends take the style's flare or wedge."""
        st = self.st
        if st.flare:
            if free0:
                kw.setdefault("flare0", st.flare)
            if free1:
                kw.setdefault("flare1", st.flare)
        if w is not None:
            kw["width"] = w
        self.stroke(line((x, y0), (x, y1)), **kw)
        if st.wedge:
            ww = w or self.V
            if free0 and foot:
                self.wedges(x, y0, ww, +1)
            if free1 and head:
                self.wedges(x, y1, ww, -1)

    def wedges(self, x, y, w, up, sides=(-1, 1)):
        """Small bracketed wedge spurs either side of a stem end at (x, y); up = +1 at a foot, -1 at a head."""
        sw, sh = self.st.wedge
        for side in sides:
            x0 = x + side * w / 2
            pts = [(x0 - side * 2, y), (x0 + side * sw, y)]
            # The bracket: a concave curve from the spur's tip back into the stem.
            for i in range(1, 13):
                t = i / 12
                pts.append((x0 + side * sw * (1 - t) ** 1.8, y + up * sh * t))
            pts.append((x0 - side * 2, y + up * sh))
            self.paths.append(poly_path(pts))

    def curl_kw(self, end):
        """The style's widening for a curved terminal at the start (0) or end (1) of a stroke."""
        if self.st.curl:
            return {f"flare{end}": self.st.curl}
        return {}

    def dot(self, cx, cy, d):
        self.paths.append(ellipse(cx, cy, d / 2, d / 2, e=2.0))

    def poly(self, pts):
        self.paths.append(poly_path(pts))

    def result(self):
        p = union_paths(self.paths)
        for c in self.clips:
            p = clip(p, c)
        for c in self.cuts:
            p = subtract(p, c)
        # Drop slivers a cut or clip can leave (anything under 600 square units: a speck at caption size).
        keep = [c for c in p.contours if abs(c.area) >= 600]
        if len(keep) != len(list(p.contours)):
            p = union_paths(keep)
        return p


def box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


# --- Shared parts -----------------------------------------------------------------------------------------------

def arch(g, xl, xr, top, yr, join_y, xt=None, end_y=0, free_end=True, taper=(0.4, 150)):
    """n's shoulder: from a thin join in the stem at xl, up over the top and down the right stem at xr to end_y."""
    V, H = g.V, g.H
    xt = xt if xt is not None else (xl + xr) / 2 + 12
    ty = top - H / 2
    j0 = (xl + V * 0.16, join_y)
    left = cubic(j0, (j0[0], join_y + (ty - join_y) * 0.72), (xt - (xt - j0[0]) * 0.62, ty), (xt, ty))
    right = sarc(xt, yr, xr - xt, ty - yr, 90, 0, e=g.st.e)
    pts = chain(left, right, line((xr, yr), (xr, end_y)))
    kw = dict(taper0=taper)
    if free_end and g.st.flare:
        kw["flare1"] = g.st.flare
    g.stroke(pts, **kw)
    if free_end and g.st.wedge:
        g.wedges(xr, end_y, V, +1)


def cup(g, xl, xr, bottom, yl, join_y, xb=None, start_y=X, free_start=True, taper=(0.4, 150)):
    """u's bowl: the left stem from start_y down, round the bottom, and up into a thin join in the stem at xr."""
    V, H = g.V, g.H
    xb = xb if xb is not None else (xl + xr) / 2 - 12
    by = bottom + H / 2
    j1 = (xr - V * 0.16, join_y)
    leftdown = line((xl, start_y), (xl, yl))
    round_ = sarc(xb, yl, xb - xl, yl - by, 180, 270, e=g.st.e)
    up = cubic((xb, by), (xb + (j1[0] - xb) * 0.62, by), (j1[0], join_y - (join_y - by) * 0.72), j1)
    kw = dict(taper1=taper)
    if free_start and g.st.flare:
        kw["flare0"] = g.st.flare
    g.stroke(chain(leftdown, round_, up), **kw)
    if free_start and g.st.wedge:
        g.wedges(xl, start_y, V, -1)


def bowl_right(g, xs, x1, top, bottom, a=128, taper=(0.42, 130)):
    """b's and p's bowl: off a stem at xs, round to the right with its outside at x1."""
    V, H = g.V, g.H
    cy = (top + bottom) / 2
    ry = (top - bottom - H) / 2
    rx = (x1 - V / 2 - (xs + V * 0.22)) / 2 + 0.0
    cx = x1 - V / 2 - rx
    # Extend the ellipse's left half into the stem so the joins land at an angle.
    rx2 = cx - (xs + V * 0.05)
    pts = chain(sarc(cx, cy, rx2, ry, a, 90, e=g.st.e), sarc(cx, cy, rx, ry, 90, -90, e=g.st.e),
                sarc(cx, cy, rx2, ry, -90, -a, e=g.st.e))
    g.stroke(pts, taper0=taper, taper1=taper)


def bowl_left(g, xs, x0, top, bottom, a=52, taper=(0.42, 130)):
    """d's and q's bowl: off a stem at xs, round to the left with its outside at x0."""
    V, H = g.V, g.H
    cy = (top + bottom) / 2
    ry = (top - bottom - H) / 2
    rx = ((xs - V * 0.22) - (x0 + V / 2)) / 2
    cx = x0 + V / 2 + rx
    rx2 = (xs - V * 0.05) - cx
    pts = chain(sarc(cx, cy, rx2, ry, a, 90, e=g.st.e), sarc(cx, cy, rx, ry, 90, 270, e=g.st.e),
                sarc(cx, cy, rx2, ry, 270, 360 - a, e=g.st.e))
    g.stroke(pts, taper0=taper, taper1=taper)


def ring(g, x0, x1, top, bottom, e=None):
    V, H = g.V, g.H
    cx, cy = (x0 + x1) / 2, (top + bottom) / 2
    rx, ry = (x1 - x0 - V) / 2, (top - bottom - H) / 2
    g.stroke(sarc(cx, cy, rx, ry, 0, 360, e=e or g.st.e), closed=True)


# --- Lowercase --------------------------------------------------------------------------------------------------

def g_n(st, m=False):
    g = G(st)
    V = g.V
    w = 462
    g.stem(V / 2, 0, X)
    arch(g, V / 2, w - V / 2, X + OA, X * 0.55, X - 150)
    return g, w


def g_m(st):
    g = G(st)
    V = g.V
    w = 742
    mid = w / 2 + 4
    g.stem(V / 2, 0, X)
    arch(g, V / 2, mid, X + OA, X * 0.56, X - 150, xt=(V / 2 + mid) / 2 + 10)
    arch(g, mid, w - V / 2, X + OA, X * 0.56, X - 150, xt=(mid + w - V / 2) / 2 + 10)
    return g, w


def g_h(st):
    g = G(st)
    V = g.V
    w = 462
    g.stem(V / 2, 0, ASC)
    arch(g, V / 2, w - V / 2, X + OA, X * 0.55, X - 150)
    return g, w


def g_u(st):
    g = G(st)
    V = g.V
    w = 462
    g.stem(w - V / 2, 0, X)
    cup(g, V / 2, w - V / 2, -OA, X * 0.45, 150)
    return g, w


def g_r(st):
    g = G(st)
    V, H = g.V, g.H
    w = 318
    g.stem(V / 2, 0, X)
    ty = X + OA - H / 2
    j0 = (V / 2 + V * 0.16, X - 150)
    xt = V + 70
    pts = chain(cubic(j0, (j0[0], X - 150 + (ty - X + 150) * 0.72), (xt - 60, ty), (xt, ty)),
                cubic((xt, ty), (xt + 60, ty), (w - 40, ty - 6), (w - 12, ty - 22)))
    g.stroke(pts, taper0=(0.4, 140), cut1=78, **g.curl_kw(1))
    return g, w


def g_l(st):
    g = G(st)
    g.stem(g.V / 2, 0, ASC)
    return g, g.V


def g_i(st):
    g = G(st)
    g.stem(g.V / 2, 0, X)
    g.dot(g.V / 2, X + 160, g.V * 1.14)
    return g, g.V


def g_j(st):
    g = G(st)
    V, H = g.V, g.H
    xs = 150
    w = xs + V / 2
    pts = chain(line((xs, X), (xs, -40)), sarc(xs - 120, -40, 120, -40 - (DESC + H / 2), 0, -90, e=st.e))
    kw = {}
    if st.flare:
        kw["flare0"] = st.flare
    g.stroke(pts, cut1=95, **kw, **g.curl_kw(1))
    if st.wedge:
        g.wedges(xs, X, V, -1)
    g.dot(xs, X + 160, V * 1.14)
    return g, w


def g_o(st):
    g = G(st)
    w = 500
    ring(g, 0, w, X + OS, -OS)
    return g, w


def g_c(st):
    g = G(st)
    V, H = g.V, g.H
    w = 452
    top, bottom = X + OS, -OS
    cx = (w + 0) / 2 + 14
    cy = X / 2
    rx = (w + 28 - V) / 2
    ry = (top - bottom - H) / 2
    pts = sarc(cx, cy, rx, ry, 42, 318, e=st.e)
    g.stroke(pts, cut0=86, cut1=94, **g.curl_kw(0), **g.curl_kw(1))
    g.clips.append(box(-50, -100, w, 900))
    return g, w


def g_e(st):
    g = G(st)
    V, H = g.V, g.H
    w = 478
    top, bottom = X + OS, -OS
    cx, cy = w / 2, X / 2
    rx, ry = (w - V) / 2, (top - bottom - H) / 2
    bar = X * 0.53
    import math
    # The bowl from the bar's right end, over the top and round to the lower right.
    # It starts square inside the bar, so the bar's right end and the bowl's outside meet flush.
    pts = sarc(cx, cy, rx, ry, 0, 322, e=st.e)
    g.stroke(pts, cut1=96, **g.curl_kw(1))
    g.stroke(line((cx - rx, bar), (w, bar)), width=H * 0.95)
    return g, w


def g_a(st):
    g = G(st)
    V, H = g.V, g.H
    w = 452
    xs = w - V / 2
    ty = X + OA - H / 2
    t0 = (38, X - 100)
    xt = (t0[0] + xs) / 2 + 6
    yr = X * 0.52
    # The hook leaves its terminal at a shallow climb, so the pen doesn't swing wide just behind the cut.
    pts = chain(cubic(t0, (t0[0] + 52, ty - 26), (xt - 86, ty), (xt, ty)),
                sarc(xt, yr, xs - xt, ty - yr, 90, 0, e=st.e), line((xs, yr), (xs, 0)))
    kw = dict(cut0=100)
    kw.update(g.curl_kw(0))
    if st.flare:
        kw["flare1"] = st.flare
    g.stroke(pts, **kw)
    if st.wedge:
        g.wedges(xs, 0, V, +1, sides=(1,))
    # The bowl.
    btop = X * 0.57
    bbot = -OS
    cyb = (btop + bbot) / 2
    ryb = (btop - bbot - H) / 2
    rxb = ((xs - V * 0.1) - V / 2) / 2
    cxb = V / 2 + rxb
    # A true ellipse (a superellipse pinched the small counter's inside edge), ending inside the stem's middle.
    pts = chain(line((xs - V * 0.1, btop - H / 2), (cxb, btop - H / 2)),
                sarc(cxb, cyb, rxb, ryb, 90, 270, e=2.0),
                sarc(cxb, cyb, rxb + V * 0.42, ryb, 270, 332, e=2.0))
    g.stroke(pts, taper1=(0.42, 120))
    return g, w


def g_s(st):
    g = G(st)
    V, H = g.V, g.H
    w = 418
    top_c, bot_c = X + OS - H / 2, -OS + H / 2
    cyu, cyl = X * 0.735, X * 0.265
    rxu = (w * 0.93 - V) / 2
    rxl = (w - V) / 2
    cxu = w * 0.035 + w * 0.93 / 2
    cxl = w / 2
    up = sarc(cxu, cyu, rxu, top_c - cyu, 24, 180, e=st.e)
    k = (cyu - cyl) * 0.58
    p0 = (cxu - rxu, cyu)
    p3 = (cxl + rxl, cyl)
    spine = cubic(p0, (p0[0], cyu - k), (p3[0], cyl + k), p3)
    low = sarc(cxl, cyl, rxl, cyl - bot_c, 0, -156, e=st.e)
    g.stroke(chain(up, spine, low), cut0=84, cut1=96, **g.curl_kw(0), **g.curl_kw(1))
    return g, w


def g_t(st):
    g = G(st)
    V, H = g.V, g.H
    xs = 46 + V / 2
    w = 300
    top = 640
    # The stem, round at its foot to the right, its top cut on a slant (New York's t).
    foot = sarc(xs + 96, 96 + (-OS + H / 2), 96, 96, 180, 270, e=st.e)
    pts = chain(line((xs, top), (xs, 96 + (-OS + H / 2))), foot,
                cubic((xs + 96, -OS + H / 2), (xs + 140, -OS + H / 2), (w - 30, -OS + H / 2 + 4), (w - 6, -OS + H / 2 + 18)))
    g.stroke(pts, cut0=28, cut1=80, **g.curl_kw(1))
    g.stroke(line((0, X - H / 2), (w - 18, X - H / 2)), width=H)
    return g, w


def g_f(st):
    g = G(st)
    V, H = g.V, g.H
    xs = 50 + V / 2
    w = 318
    tc = ASC + OS - H / 2
    pts = chain(line((xs, 0), (xs, ASC - 130)), sarc(xs + 120, ASC - 130, 120, tc - (ASC - 130), 180, 90, e=st.e),
                cubic((xs + 120, tc), (xs + 170, tc), (w - 20, tc - 4), (w + 4, tc - 20)))
    kw = dict(cut1=80)
    kw.update(g.curl_kw(1))
    if st.flare:
        kw["flare0"] = st.flare
    g.stroke(pts, **kw)
    if st.wedge:
        g.wedges(xs, 0, V, +1)
    g.stroke(line((0, X - H / 2), (w - 26, X - H / 2)), width=H)
    return g, w


def g_d(st):
    g = G(st)
    V = g.V
    w = 500
    xs = w - V / 2
    g.stem(xs, 0, ASC)
    bowl_left(g, xs, 0, X + OS, -OS)
    return g, w


def g_b(st):
    g = G(st)
    V = g.V
    w = 500
    g.stem(V / 2, 0, ASC)
    bowl_right(g, V / 2, w, X + OS, -OS)
    return g, w


def g_p(st):
    g = G(st)
    V = g.V
    w = 500
    g.stem(V / 2, DESC, X)
    bowl_right(g, V / 2, w, X + OS, -OS)
    return g, w


def g_q(st):
    g = G(st)
    V = g.V
    w = 500
    xs = w - V / 2
    g.stem(xs, DESC, X)
    bowl_left(g, xs, 0, X + OS, -OS)
    return g, w


def g_g(st):
    g = G(st)
    V, H = g.V, g.H
    w = 500
    xs = w - V / 2
    yb = -40
    pts = chain(line((xs, X), (xs, yb)), sarc(xs - 205, yb, 205, yb - (DESC - OS + H / 2), 0, -90, e=st.e),
                cubic((xs - 205, DESC - OS + H / 2), (xs - 290, DESC - OS + H / 2), (40, DESC + 30), (20, DESC + 58)))
    kw = dict(cut1=100)
    kw.update(g.curl_kw(1))
    if st.flare:
        kw["flare0"] = st.flare
    g.stroke(pts, **kw)
    if st.wedge:
        g.wedges(xs, X, V, -1, sides=(1,))
    bowl_left(g, xs, 0, X + OS, 30 - OS)
    return g, w


def g_v(st, w=500, depth=0):
    g = G(st)
    V, H = g.V, g.H
    return _v(g, 0, w, X, 0), w


SLASH = 0.72     # a / stroke against a \\ stroke (New York's broad-nib habit, kept mild)


def _v(g, x0, x1, top, bottom, apex_w=None, caps=False):
    """A v from x0 to x1 (ink), top to a flat-cut point at bottom: the \\ arm heavy, the / arm light."""
    V = g.V
    d = V * 0.98
    dr = V * SLASH
    mid = (x0 + x1) / 2
    tl = (x0 + d / 2, top)
    tr = (x1 - dr / 2, top)
    ap = (mid + (d - dr) / 4, bottom - 26)
    kw = {}
    if g.st.flare:
        kw["flare0"] = g.st.flare
    g.stroke(line(tl, ap), cut0=0, width=d, taper1=(0.86, 120), **kw)
    g.stroke(line(tr, ap), cut0=0, width=dr, taper1=(0.9, 120), **kw)
    g.clips.append(box(-3000, bottom, 3000, top + 300))
    if g.st.wedge:
        g.wedges(tl[0], top, d, -1)
        g.wedges(tr[0], top, dr, -1)
    return g


def g_w(st):
    g = G(st)
    w = 720
    _v(g, 0, w * 0.56, X, 0)
    _v(g, w * 0.44, w, X, 0)
    return g, w


def g_y(st):
    """v's arms, the light one running on through the baseline into the descender and turning left at its end."""
    g = G(st)
    V, H = g.V, g.H
    w = 500
    d, dr = V * 0.98, V * SLASH
    tl = (d / 2, X)
    tr = (w - dr / 2, X)
    jx = w * 0.53                      # where the heavy arm meets the light one, on the baseline
    # The light arm's line, from tr through (jx, 0).
    sx, sy = jx - tr[0], 0 - X
    def at(yy):
        return (tr[0] + sx * (yy - X) / sy, yy)
    kw = {}
    if st.flare:
        kw["flare0"] = st.flare
    g.stroke(line(tl, (jx + 8, -6)), cut0=0, width=d, taper1=(0.82, 140), **kw)
    bend = at(DESC + 90)
    tail = (bend[0] - 92, DESC + H / 2 - OS + 2)
    pts = chain(line(tr, bend), cubic(bend, at(DESC + 40), (bend[0] - 34, tail[1]), tail))
    g.stroke(pts, cut0=0, cut1=92, width=dr, flare1=st.curl or (1.0, 1))
    g.clips.append(box(-200, DESC - 40, w + 200, X + 300))
    if st.wedge:
        g.wedges(tl[0], X, d, -1)
        g.wedges(tr[0], X, dr, -1)
    return g, w


def g_x(st):
    g = G(st)
    V = g.V
    w = 480
    d = V * 0.86
    kw = {}
    g.stroke(line((d / 2, X), (w - d / 2, 0)), cut0=0, cut1=0, width=V * 0.98)
    g.stroke(line((w - V * SLASH / 2, X), (V * SLASH / 2, 0)), cut0=0, cut1=0, width=V * SLASH)
    g.clips.append(box(-100, 0, w + 100, X))
    return g, w


def g_k(st):
    g = G(st)
    V = g.V
    w = 470
    g.stem(V / 2, 0, ASC)
    g.stroke(line((w - V * SLASH / 2 - 6, X), (V * 0.9, X * 0.26)), cut0=0, width=V * SLASH, taper1=(0.8, 80))
    g.stroke(line((V * 1.45, X * 0.47), (w - V * 0.49, 0)), cut1=0, width=V * 0.98)
    g.clips.append(box(-100, 0, w + 100, ASC + 50))
    return g, w


def g_z(st):
    g = G(st)
    V, H = g.V, g.H
    w = 420
    g.stroke(line((10, X - H / 2), (w - 4, X - H / 2)), width=H)
    g.stroke(line((4, H / 2), (w, H / 2)), width=H)
    g.stroke(line((w - V * 0.62, X - H * 0.7), (V * 0.62, H * 0.7)), width=V * 0.96)
    g.clips.append(box(0, 0, w, X))
    return g, w


LOWER = {
    "a": g_a, "b": g_b, "c": g_c, "d": g_d, "e": g_e, "f": g_f, "g": g_g, "h": g_h, "i": g_i, "j": g_j, "k": g_k,
    "l": g_l, "m": g_m, "n": g_n, "o": g_o, "p": g_p, "q": g_q, "r": g_r, "s": g_s, "t": g_t, "u": g_u, "v": g_v,
    "w": g_w, "x": g_x, "y": g_y, "z": g_z,
}



# --- Capitals ---------------------------------------------------------------------------------------------------

OC = 12      # capitals' overshoot


def cg(st):
    return G(st, caps=True)


def cbar(g, y, x0, x1, w=None):
    g.stroke(line((x0, y), (x1, y)), width=w or g.H)


def c_H(st):
    g = cg(st); V = g.V; w = 600
    g.stem(V / 2, 0, C); g.stem(w - V / 2, 0, C)
    cbar(g, C * 0.505, V / 2, w - V / 2)
    return g, w


def c_I(st):
    g = cg(st)
    g.stem(g.V / 2, 0, C)
    return g, g.V


def c_T(st):
    g = cg(st); V, H = g.V, g.H; w = 580
    g.stem(w / 2, 0, C - H / 2, free1=False)
    cbar(g, C - H / 2, 0, w)
    return g, w


def c_E(st):
    g = cg(st); V, H = g.V, g.H; w = 470
    g.stem(V / 2, 0, C, free0=False, free1=False)
    cbar(g, C - H / 2, V / 2, w)
    cbar(g, C * 0.505, V / 2, w - 34)
    cbar(g, H / 2, V / 2, w + 4)
    return g, w + 4


def c_F(st):
    g = cg(st); V, H = g.V, g.H; w = 456
    g.stem(V / 2, 0, C, free1=False)
    cbar(g, C - H / 2, V / 2, w)
    cbar(g, C * 0.48, V / 2, w - 40)
    return g, w


def c_L(st):
    g = cg(st); V, H = g.V, g.H; w = 446
    g.stem(V / 2, 0, C, free0=False)
    cbar(g, H / 2, V / 2, w)
    return g, w


def _pbowl(g, top, bot, xr, xs):
    """P's, B's and R's bowl: off the stem at xs along the top, round on the right at xr (ink), back along bot."""
    V, H = g.V, g.H
    tc, bc = top - H / 2, bot + H / 2
    ry = (tc - bc) / 2
    rx = min(ry * 1.05, (xr - V / 2) - xs - 40)
    cx = xr - V / 2 - rx
    pts = chain(line((xs, tc), (cx, tc)), sarc(cx, (tc + bc) / 2, rx, ry, 90, -90, e=g.st.e), line((cx, bc), (xs, bc)))
    g.stroke(pts)
    return cx, bc


def c_P(st):
    g = cg(st); V = g.V; w = 540
    g.stem(V / 2, 0, C, free1=False)
    _pbowl(g, C, C * 0.43, w, V / 2)
    return g, w


def c_R(st):
    g = cg(st); V = g.V; w = 566
    g.stem(V / 2, 0, C, free1=False)
    cx, bc = _pbowl(g, C, C * 0.44, w - 22, V / 2)
    g.stroke(line((cx - 30, bc), (w - V * 0.5, -40)), width=V * 0.98, cut1=0)
    g.clips.append(box(-100, 0, w + 100, C + 100))
    return g, w


def c_B(st):
    g = cg(st); V = g.V; w = 560
    g.stem(V / 2, 0, C, free0=False, free1=False)
    _pbowl(g, C, C * 0.47, w - 26, V / 2)
    _pbowl(g, C * 0.47 + g.H, 0, w, V / 2)
    return g, w


def c_D(st):
    g = cg(st); V, H = g.V, g.H; w = 630
    g.stem(V / 2, 0, C, free0=False, free1=False)
    tc, bc = C - H / 2, H / 2
    ry = (tc - bc) / 2
    rx = ry * 0.92
    cx = w - V / 2 - rx
    g.stroke(chain(line((V / 2, tc), (cx, tc)), sarc(cx, C / 2, rx, ry, 90, -90, e=st.e), line((cx, bc), (V / 2, bc))))
    return g, w


def c_O(st):
    g = cg(st); w = 690
    ring(g, 0, w, C + OC, -OC)
    return g, w


def c_Q(st):
    g = cg(st); V, H = g.V, g.H; w = 690
    ring(g, 0, w, C + OC, -OC)
    g.stroke(cubic((w * 0.56, H * 0.9), (w * 0.66, -30), (w * 0.8, -110), (w + 10, -150)), width=None, cut1=80,
             taper0=(0.7, 60))
    return g, w


def c_C(st):
    g = cg(st); V, H = g.V, g.H; w = 610
    top, bottom = C + OC, -OC
    rx = (w + 34 - V) / 2
    cx = rx + V / 2
    ry = (top - bottom - H) / 2
    g.stroke(sarc(cx, C / 2, rx, ry, 44, 316, e=st.e), cut0=88, cut1=92, **g.curl_kw(0), **g.curl_kw(1))
    g.clips.append(box(-50, -100, w, 900))
    return g, w


def c_G(st):
    g = cg(st); V, H = g.V, g.H; w = 640
    top, bottom = C + OC, -OC
    rx = (w - V) / 2
    cx = w / 2
    ry = (top - bottom - H) / 2
    yb = C * 0.43
    g.stroke(sarc(cx, C / 2, rx, ry, 42, 334, e=st.e), cut0=88, **g.curl_kw(0))
    g.stroke(line((w - V / 2, yb), (w - V / 2, 60)), width=V)
    cbar(g, yb - H / 2, w * 0.53, w - V / 2)
    return g, w


def c_S(st):
    g = cg(st); V, H = g.V, g.H; w = 540
    top_c, bot_c = C + OC - H / 2, -OC + H / 2
    cyu, cyl = C * 0.745, C * 0.262
    rxu = (w * 0.92 - V) / 2
    rxl = (w - V) / 2
    cxu = w * 0.04 + w * 0.92 / 2
    cxl = w / 2
    up = sarc(cxu, cyu, rxu, top_c - cyu, 26, 180, e=st.e)
    k = (cyu - cyl) * 0.58
    p0 = (cxu - rxu, cyu)
    p3 = (cxl + rxl, cyl)
    spine = cubic(p0, (p0[0], cyu - k), (p3[0], cyl + k), p3)
    low = sarc(cxl, cyl, rxl, cyl - bot_c, 0, -154, e=st.e)
    g.stroke(chain(up, spine, low), cut0=84, cut1=96, **g.curl_kw(0), **g.curl_kw(1))
    return g, w


def c_A(st):
    g = cg(st); V, H = g.V, g.H; w = 650
    d, dl = V * 0.98, V * SLASH
    ap = (w / 2 - (d - dl) / 4, C + 30)
    g.stroke(line((dl / 2, 0), ap), width=dl, cut0=0, taper1=(0.9, 100))
    g.stroke(line((w - d / 2, 0), ap), width=d, cut0=0, taper1=(0.86, 100))
    g.clips.append(box(-100, 0, w + 100, C))
    cbar(g, C * 0.27, w * 0.2, w * 0.8)
    if st.wedge:
        g.wedges(dl / 2, 0, dl, 1); g.wedges(w - d / 2, 0, d, 1)
    return g, w


def c_V(st):
    g = cg(st); w = 640
    _v(g, 0, w, C, 0)
    return g, w


def c_W(st):
    g = cg(st); w = 930
    _v(g, 0, w * 0.56, C, 0)
    _v(g, w * 0.44, w, C, 0)
    return g, w


def c_X(st):
    g = cg(st); V = g.V; w = 620
    g.stroke(line((V * 0.98 / 2, C), (w - V * 0.98 / 2, 0)), cut0=0, cut1=0, width=V * 0.98)
    g.stroke(line((w - V * SLASH / 2, C), (V * SLASH / 2, 0)), cut0=0, cut1=0, width=V * SLASH)
    g.clips.append(box(-100, 0, w + 100, C))
    return g, w


def c_Y(st):
    g = cg(st); V = g.V; w = 610
    jy = C * 0.42
    g.stroke(line((V * 0.98 / 2, C), (w / 2, jy - 10)), cut0=0, width=V * 0.98)
    g.stroke(line((w - V * SLASH / 2, C), (w / 2, jy - 10)), cut0=0, width=V * SLASH)
    g.stem(w / 2, 0, jy, free1=False)
    g.clips.append(box(-100, -10, w + 100, C))
    return g, w


def c_K(st):
    g = cg(st); V = g.V; w = 586
    g.stem(V / 2, 0, C)
    g.stroke(line((w - V * SLASH / 2 - 6, C), (V * 0.8, C * 0.3)), cut0=0, width=V * SLASH)
    g.stroke(line((V * 1.6, C * 0.47), (w - V * 0.49, 0)), cut1=0, width=V * 0.98)
    g.clips.append(box(-100, 0, w + 100, C))
    return g, w


def c_M(st):
    g = cg(st); V = g.V; w = 760
    sv = V * 0.86
    g.stem(sv / 2, 0, C, w=sv)
    g.stem(w - sv / 2, 0, C, w=sv)
    g.stroke(line((sv * 0.5, C), (w / 2, -30)), width=V * 0.98)
    g.stroke(line((w - sv * 0.5, C), (w / 2, -30)), width=V * SLASH)
    g.clips.append(box(-100, 0, w + 100, C))
    return g, w


def c_N(st):
    g = cg(st); V = g.V; w = 620
    sv = V * 0.82
    g.stem(sv / 2, 0, C, w=sv, free1=False)
    g.stem(w - sv / 2, 0, C, w=sv, free0=False)
    g.stroke(line((sv * 0.3, C + 40), (w - sv * 0.3, -40)), width=V * 1.02)
    g.clips.append(box(0, 0, w, C))
    return g, w


def c_Z(st):
    g = cg(st); V, H = g.V, g.H; w = 556
    cbar(g, C - H / 2, 16, w - 4)
    cbar(g, H / 2, 4, w)
    g.stroke(line((w - V * 0.62, C - H * 0.7), (V * 0.62, H * 0.7)), width=V * 0.98)
    g.clips.append(box(0, 0, w, C))
    return g, w


def c_U(st):
    g = cg(st); V, H = g.V, g.H; w = 610
    yl = C * 0.38
    bc = -OC + H / 2
    rx = (w - V) / 2
    pts = chain(line((V / 2, C), (V / 2, yl)), sarc(w / 2, yl, rx, yl - bc, 180, 360, e=st.e), line((w - V / 2, yl), (w - V / 2, C)))
    kw = {}
    if st.flare:
        kw = dict(flare0=st.flare, flare1=st.flare)
    g.stroke(pts, **kw)
    if st.wedge:
        g.wedges(V / 2, C, V, -1); g.wedges(w - V / 2, C, V, -1)
    return g, w


def c_J(st):
    g = cg(st); V, H = g.V, g.H; w = 400
    xs = w - V / 2
    yl = C * 0.3
    bc = -OC + H / 2
    rx = 150
    pts = chain(line((xs, C), (xs, yl)), sarc(xs - rx, yl, rx, yl - bc, 0, -90, e=st.e),
                cubic((xs - rx, bc), (xs - rx - 70, bc), (30, bc + 30), (10, bc + 70)))
    kw = {}
    if st.flare:
        kw["flare0"] = st.flare
    g.stroke(pts, cut1=96, **kw, **g.curl_kw(1))
    if st.wedge:
        g.wedges(xs, C, V, -1)
    return g, w


UPPER = {c: globals()["c_" + c] for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ"}


# --- Figures (lining, cap height) ------------------------------------------------------------------------------

def f_0(st):
    g = cg(st); w = 520
    ring(g, 0, w, C + OC, -OC, e=2.2)
    return g, w


def f_1(st):
    g = cg(st); V, H = g.V, g.H; w = 330
    xs = w - V / 2
    g.stem(xs, 0, C - 10, free1=False)
    g.stroke(cubic((xs + 10, C - H / 2 + 4), (xs - 60, C - 60), (xs - 150, C - 130), (0, C - 150)), width=H * 1.05, cut1=90)
    g.clips.append(box(-50, 0, w, C))
    return g, w


def f_2(st):
    g = cg(st); V, H = g.V, g.H; w = 500
    tc = C + OC - H / 2
    cy = C * 0.69
    rx = (w - V) / 2
    cx = w / 2
    pts = chain(sarc(cx, cy, rx, tc - cy, 158, 0, e=st.e),
                cubic((cx + rx, cy), (cx + rx, cy - 140), (110, 150), (V * 0.45, H / 2 + 4)))
    g.stroke(pts, cut0=96, **g.curl_kw(0))
    cbar(g, H / 2, 6, w)
    g.clips.append(box(-50, 0, w + 50, C + 60))
    return g, w


def f_3(st):
    g = cg(st); V, H = g.V, g.H; w = 500
    tc, bc = C + OC - H / 2, -OC + H / 2
    mid = C * 0.555
    cyu = (tc + mid) / 2
    rxu = (w * 0.9 - V) / 2
    cxu = w * 0.05 + w * 0.9 / 2 - 4
    g.stroke(chain(sarc(cxu, cyu, rxu, tc - cyu, 150, -90, e=st.e), line((cxu, mid), (w * 0.4, mid))), cut0=96, **g.curl_kw(0))
    cyl = (mid + bc) / 2
    rxl = (w - V) / 2
    cxl = w / 2
    g.stroke(chain(line((w * 0.4, mid), (cxl, mid)), sarc(cxl, cyl, rxl, mid - cyl, 90, -152, e=st.e)), cut1=96, **g.curl_kw(1))
    return g, w


def f_4(st):
    g = cg(st); V, H = g.V, g.H; w = 540
    xs = w * 0.72
    yb = C * 0.27
    g.stem(xs, 0, C, free1=False)
    g.stroke(line((xs + 10, C + 10), (V * 0.3, yb - H * 0.3)), width=V * SLASH)
    cbar(g, yb, V * 0.2, w)
    g.clips.append(box(0, 0, w, C))
    return g, w


def f_5(st):
    g = cg(st); V, H = g.V, g.H; w = 500
    bc = -OC + H / 2
    top = C - H / 2
    sx = V * 0.62
    cbar(g, top, sx - V * 0.3, w - 20)
    g.stroke(line((sx, top), (sx - 14, C * 0.47)), width=V * 0.86)
    shoulder = C * 0.6
    cy = (shoulder + bc) / 2 + 0
    rx = (w - V) / 2
    cx = w / 2
    pts = chain(cubic((sx - 10, C * 0.5), (sx + 60, shoulder - H / 2 + 6), (cx - 40, shoulder - H / 2), (cx, shoulder - H / 2)),
                sarc(cx, cy, rx, shoulder - H / 2 - cy, 90, -154, e=st.e))
    g.stroke(pts, cut1=96, taper0=(0.6, 60), **g.curl_kw(1))
    return g, w


def f_6(st):
    g = cg(st); V, H = g.V, g.H; w = 520
    bt = C * 0.62
    ring(g, 0, w, bt, -OC)
    tc = C + OC - H / 2
    cy = (bt - H / 2 - OC + H / 2) / 2
    rx = (w - V) / 2
    pts = chain(cubic((w - 60, tc - 50), (w - 120, tc + 2), (w * 0.5, tc), (w * 0.38, tc - 20)),
                cubic((w * 0.38, tc - 20), (V * 0.6, tc - 120), (V / 2, bt), (V / 2, cy)))
    g.stroke(pts, cut0=88, **g.curl_kw(0))
    return g, w


def f_9(st):
    g, w = f_6(st)
    g.paths = [p.transform if False else p for p in g.paths]
    return _rot180(g, w, C), w


def _rot180(g, w, h):
    out = []
    for p in g.paths:
        q = pathops.Path()
        pen = q.getPen()
        from fontTools.pens.transformPen import TransformPen
        p.draw(TransformPen(pen, (-1, 0, 0, -1, w, h)))
        out.append(q)
    g.paths = out
    return g


def f_7(st):
    g = cg(st); V, H = g.V, g.H; w = 480
    cbar(g, C - H / 2, 0, w)
    g.stroke(cubic((w - V * 0.4, C - H * 0.6), (w * 0.62, C * 0.5), (w * 0.42, C * 0.24), (w * 0.38, -20)), width=V * 0.96, cut1=0)
    g.clips.append(box(-50, 0, w + 50, C))
    return g, w


def f_8(st):
    g = cg(st); V, H = g.V, g.H; w = 520
    mid = C * 0.56
    ring(g, w * 0.06, w * 0.94, C + OC, mid - H / 2 + 6)
    ring(g, 0, w, mid + H / 2 - 6, -OC)
    return g, w


FIGS = {"zero": ("0", f_0), "one": ("1", f_1), "two": ("2", f_2), "three": ("3", f_3), "four": ("4", f_4),
        "five": ("5", f_5), "six": ("6", f_6), "seven": ("7", f_7), "eight": ("8", f_8), "nine": ("9", f_9)}


# --- Punctuation -------------------------------------------------------------------------------------------------

def p_period(st):
    g = G(st); d = g.V * 1.16
    g.dot(d / 2, d / 2 - 2, d)
    return g, d


def p_comma(st):
    g = G(st); V, H = g.V, g.H; d = V * 1.16
    g.dot(d / 2, d / 2 - 2, d)
    g.stroke(cubic((d * 0.62, d * 0.5), (d * 0.78, 0), (d * 0.6, -80), (d * 0.12, -150)), width=V * 0.7, taper1=(0.35, 160))
    g.clips.append(box(-10, -200, d + 10, d))
    return g, d


def p_colon(st):
    g = G(st); d = g.V * 1.16
    g.dot(d / 2, d / 2 - 2, d); g.dot(d / 2, X - d / 2 + 2, d)
    return g, d


def p_semicolon(st):
    g, d = p_comma(st)
    g.dot(d / 2, X - d / 2 + 2, d)
    return g, d


def p_hyphen(st):
    g = G(st); w = 270
    cbar(g, X * 0.48, 0, w, w=g.H * 1.2)
    return g, w


def p_endash(st):
    g = G(st); w = 500
    cbar(g, X * 0.48, 0, w, w=g.H * 1.1)
    return g, w


def p_emdash(st):
    g = G(st); w = 960
    cbar(g, X * 0.48, 0, w, w=g.H * 1.1)
    return g, w


def p_exclam(st):
    g = cg(st); V = g.V; d = V * 1.16
    g.stroke(line((d / 2, C), (d / 2, C * 0.3)), width=V, taper1=(0.62, 300))
    g.dot(d / 2, d / 2 - 2, d)
    return g, d


def p_question(st):
    g = cg(st); V, H = g.V, g.H; w = 440
    tc = C + OC - H / 2
    cy = C * 0.7
    rx = (w - V) / 2
    cx = w / 2
    d = V * 1.16
    pts = chain(sarc(cx, cy, rx, tc - cy, 160, 0, e=st.e),
                cubic((cx + rx, cy), (cx + rx, cy - 100), (cx + 4, C * 0.48), (cx, C * 0.28)))
    g.stroke(pts, cut0=96, taper1=(0.7, 120), **g.curl_kw(0))
    g.dot(cx, d / 2 - 2, d)
    return g, w


def p_quotesingle(st):
    g = cg(st); V = g.V
    g.stroke(line((V * 0.45, C + 12), (V * 0.45, C - 230)), width=V * 0.9, taper1=(0.5, 230))
    return g, V * 0.9


def p_quotedbl(st):
    g = cg(st); V = g.V
    for x in (V * 0.45, V * 0.45 + V * 1.5):
        g.stroke(line((x, C + 12), (x, C - 230)), width=V * 0.9, taper1=(0.5, 230))
    return g, V * 2.4


def _curly(g, x, y, down=True):
    """A raised comma: a quote or apostrophe, its dot at (x, y)."""
    V = g.V
    d = V * 1.08
    if down:
        g.dot(x, y, d)
        g.stroke(cubic((x + d * 0.12, y), (x + d * 0.3, y - d * 0.5), (x + d * 0.1, y - 110), (x - d * 0.38, y - 160)),
                 width=V * 0.66, taper1=(0.35, 140))
    else:
        g.dot(x, y, d)
        g.stroke(cubic((x - d * 0.12, y), (x - d * 0.3, y + d * 0.5), (x - d * 0.1, y + 110), (x + d * 0.38, y + 160)),
                 width=V * 0.66, taper1=(0.35, 140))


def p_quoteright(st):
    g = cg(st); d = g.V * 1.08
    _curly(g, d / 2, C - d / 2 + 10 - 40, True)
    g.clips.append(box(-60, C - 300, d + 30, C + 60))
    return g, d


def p_quoteleft(st):
    g = cg(st); d = g.V * 1.08
    _curly(g, d / 2, C - 160 + d / 2 - 30, False)
    return g, d


def p_quotedblright(st):
    g = cg(st); d = g.V * 1.08
    for x in (d / 2, d / 2 + d * 1.35):
        _curly(g, x, C - d / 2 + 10 - 40, True)
    return g, d * 2.35


def p_quotedblleft(st):
    g = cg(st); d = g.V * 1.08
    for x in (d / 2, d / 2 + d * 1.35):
        _curly(g, x, C - 160 + d / 2 - 30, False)
    return g, d * 2.35


def p_parenleft(st):
    g = cg(st); V, H = g.V, g.H; w = 210
    g.stroke(sarc(w + 150, C * 0.4, w + 150 - V * 0.4, 520, 122, 238, e=2.0), width=V * 0.8, cut0=0, cut1=0)
    return g, w


def p_parenright(st):
    g = cg(st); V, H = g.V, g.H; w = 210
    g.stroke(sarc(-150, C * 0.4, w + 150 - V * 0.4, 520, 58, -58, e=2.0), width=V * 0.8, cut0=0, cut1=0)
    return g, w


def p_slash(st):
    g = cg(st); V = g.V; w = 330
    g.stroke(line((w - V * 0.4, C + 30), (V * 0.4, -120)), width=V * SLASH, cut0=0, cut1=0)
    g.clips.append(box(0, -100, w, C + 10))
    return g, w


def p_ampersand(st):
    """An et-style ampersand: a small upper loop, a bowl below, and the tail kicking out right."""
    g = cg(st); V, H = g.V, g.H; w = 640
    tc, bc = C + OC - H / 2, -OC + H / 2
    # Upper loop (narrow), from its right side, over the top, down the left, crossing to the lower right.
    cyu = C * 0.76
    rxu = 120
    cxu = 230
    pts = chain(sarc(cxu, cyu, rxu, tc - cyu, -40, 180, e=st.e),
                cubic((cxu - rxu, cyu), (cxu - rxu, cyu - 120), (cxu + 30, C * 0.45), (w - 40, -20)))
    g.stroke(pts, width=None, cut1=0)
    # The lower bowl, from the loop's right side down and round to the right arm.
    cyl = C * 0.29
    rxl = 230
    cxl = rxl + V / 2
    pts = chain(cubic((cxu + rxu * 0.8, cyu - (tc - cyu) * 0.6), (cxu + 40, C * 0.5), (cxl - rxl, cyl + 120), (cxl - rxl, cyl)),
                sarc(cxl, cyl, rxl, cyl - bc, 180, 300, e=st.e), cubic((cxl + rxl * 0.5, bc + 4), (w - 140, 150), (w - 60, C * 0.42), (w - 40, C * 0.48)))
    g.stroke(pts, cut1=0, taper0=(0.6, 80))
    g.clips.append(box(-50, 0, w + 50, C + 40))
    return g, w


PUNCT = {"period": (".", p_period), "comma": (",", p_comma), "colon": (":", p_colon), "semicolon": (";", p_semicolon),
         "hyphen": ("-", p_hyphen), "endash": ("–", p_endash), "emdash": ("—", p_emdash),
         "exclam": ("!", p_exclam), "question": ("?", p_question), "quotesingle": ("'", p_quotesingle),
         "quotedbl": ('"', p_quotedbl), "quoteright": ("’", p_quoteright), "quoteleft": ("‘", p_quoteleft),
         "quotedblright": ("”", p_quotedblright), "quotedblleft": ("“", p_quotedblleft),
         "parenleft": ("(", p_parenleft), "parenright": (")", p_parenright), "slash": ("/", p_slash),
         "ampersand": ("&", p_ampersand)}


SB = {}


def all_glyphs(st):
    """{glyph name: (unicode, outline)}."""
    from spacing import LOWER_SB, UPPER_SB, FIG_SB, PUNCT_SB
    out = {}
    for ch, fn in LOWER.items():
        g, w = fn(st)
        out[ch] = (ord(ch), g.result())
        SB[ch] = LOWER_SB[ch]
    for ch, fn in UPPER.items():
        g, w = fn(st)
        out[ch] = (ord(ch), g.result())
        SB[ch] = UPPER_SB[ch]
    for name, (ch, fn) in FIGS.items():
        g, w = fn(st)
        out[name] = (ord(ch), g.result())
        SB[name] = FIG_SB.get(name, (40, 40))
    for name, (ch, fn) in PUNCT.items():
        g, w = fn(st)
        out[name] = (ord(ch), g.result())
        SB[name] = PUNCT_SB.get(name, (40, 40))
    return out
