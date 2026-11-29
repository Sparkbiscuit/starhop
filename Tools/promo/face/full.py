"""Starhop, the face: round 6's F2 (Nick, 2026-11-29: "F2 is perfect. Let's carry it forward."), finished with the
rest of its character set. Rounds 4 to 6 drew only what the captions needed (the lowercase, H, S and Y, the comma and
the period); this draws the other capitals, the figures and the punctuation by the same rules:

- Rounds are F2's superellipse (exponent 2.4), sides as thick as the stems, tops and bottoms as the bars.
- Every free end is cut on the 24 degree slant, leaning with its radius (`r4.cut_end`, lean="radius").
- Diagonals end in F2's short flats; joins thin where a round leaves a stem.
- Spaced by area against n and H, with F2's floor; figures with the capitals.

Drawn from nothing: no outline of any other font is traced, edited or interpolated (docs/design/face.md).

    Tools/promo/face/build.sh --full      writes fonts/Starhop-Semibold.otf
"""
import math

import r4
import r6
from r4 import caps, stem, cut_end, o_ring, hook, dot, wh_for, _vee, g_s
from geo import se, rect, poly, U, D, I, above, below, right_of, left_of, ring, rot180, mirror, flipv, stroke, \
    drop_specks, diag
from pen import cubic, sarc, chain, line

FACE = r6.SPECS["f2"].but(name="Starhop")


# --- Helpers ----------------------------------------------------------------------------------------------------

def flat_bowl(sp, x_in, w, y0, y1, tv, th, k=1.08):
    """A capital's bowl off a stem (B, D, P, R): flat along the top and bottom from the stem, then a superellipse
    round on the right. x_in: the stem's inner edge; w: the bowl's outer right; the round's width is k times its
    half-height, so a short bowl turns as a long one does."""
    ry = (y1 - y0) / 2
    yc = (y0 + y1) / 2
    rx = min((w - x_in) * 0.80, ry * k)
    xm = w - rx
    outer = U(rect(0, y0, xm + 1, y1), I(se(xm, yc, rx, ry, sp.e), right_of(xm)))
    counter = U(rect(x_in, y0 + th, xm + 1, y1 - th), I(se(xm, yc, rx - tv, ry - th, sp.e), right_of(xm)))
    return D(outer, counter), xm


def cap_ring(sp, w, top=None, bot=0, tv=None, th=None):
    c = caps(sp)
    top = sp.C if top is None else top
    return o_ring(c, 0, w, top, bot, tv or sp.CV, th or sp.CH)


def para(p0, p1, t):
    """A straight stroke from p0 to p1 with level ends, t thick square across it."""
    return diag(p0, p1, wh_for(t, p0, p1))


def bar_stroke(p0, p1, t):
    """A straight stroke t thick with ends square to it (arrows, the asterisk's spokes, x's)."""
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    L = math.hypot(dx, dy)
    nx, ny = -dy / L * t / 2, dx / L * t / 2
    return poly([(p0[0] + nx, p0[1] + ny), (p1[0] + nx, p1[1] + ny), (p1[0] - nx, p1[1] - ny),
                 (p0[0] - nx, p0[1] - ny)])


# --- Capitals ---------------------------------------------------------------------------------------------------

def c_A(sp):
    # Wider than the V and a little lighter in its strokes, so the counter over the bar stays open at this weight.
    C, t = sp.C, sp.CV * 0.94
    w = C * 0.99
    flat = sp.CV * sp.apex_w
    v, whl, whr = _vee(0, w, C, 0, t, t * 0.90, flat)
    a = flipv(v, C)
    yb = C * 0.19
    hull = poly([(0, 0), (w, 0), (w / 2 + flat / 2, C), (w / 2 - flat / 2, C)])
    bar = I(rect(0, yb, w, yb + sp.CH * 0.92), hull)
    return U(a, bar)


def c_B(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    ym = C * 0.535
    hm = H * 0.92
    up, _ = flat_bowl(sp, V, C * 0.74, ym - hm / 2, C, V * 0.96, H)
    lo, _ = flat_bowl(sp, V, C * 0.80, 0, ym + hm / 2, V, H)
    return U(rect(0, 0, V, C), up, lo)


def c_C(sp):
    c = caps(sp)
    w = sp.C * 0.92
    p = cap_ring(sp, w)
    cx, cy, rx, ry = w / 2, sp.C / 2, w / 2, sp.C / 2 + sp.OS
    p = cut_end(c, p, cx, cy, rx - sp.CV, ry - sp.CH, sp.c_open + 4, "ccw", rx=rx, ry=ry)
    return cut_end(c, p, cx, cy, rx - sp.CV, ry - sp.CH, -(sp.c_open + 4), "cw")


def c_D(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    b, _ = flat_bowl(sp, V, C * 0.90, 0, C, V, H, k=0.92)
    return U(rect(0, 0, V, C), b)


def c_E(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    w = C * 0.70
    return U(rect(0, 0, V, C), rect(0, C - H, w - 8, C), rect(V - 1, C * 0.47 - H * 0.46, w - 36, C * 0.47 + H * 0.46),
             rect(0, 0, w, H))


def c_F(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    w = C * 0.67
    return U(rect(0, 0, V, C), rect(0, C - H, w, C), rect(V - 1, C * 0.45 - H * 0.46, w - 34, C * 0.45 + H * 0.46))


def c_G(sp):
    c = caps(sp)
    C, V, H = sp.C, sp.CV, sp.CH
    w = C * 0.98
    p = cap_ring(sp, w)
    cx, cy, rx, ry = w / 2, C / 2, w / 2, C / 2 + sp.OS
    p = cut_end(c, p, cx, cy, rx - V, ry - H, sp.c_open + 4, "ccw", rx=rx, ry=ry)
    # The right side rises to the bar and stops level with its top; the bar runs in from the outer edge.
    yb = C * 0.47
    p = D(p, I(right_of(cx), I(above(yb), below(cy + 2))))
    xo = cx + rx * (1 - ((cy - yb) / ry) ** sp.e) ** (1 / sp.e)
    bar = rect(w * 0.53, yb - H * 0.94, xo, yb)
    stem_r = I(rect(xo - V, 0, xo, yb), se(cx, cy, rx, ry, sp.e))
    return U(p, bar, stem_r)


def c_H(sp):
    return r4.c_H(sp)


def c_I(sp):
    return rect(0, 0, sp.CV, sp.C)


def c_J(sp):
    c = caps(sp)
    C, V = sp.C, sp.CV
    w = C * 0.66
    ry = C * 0.34
    yc = ry - sp.OS
    b = hook(c, "R", w - V, w, yc, ry, "bottom", -158)
    return U(b, rect(w - V, yc - 1, w, C))


def c_K(sp):
    C, V = sp.C, sp.CV
    w = C * 0.86
    t = V * 0.98
    yj = C * 0.36
    wa = wh_for(t, (w, C), (V, yj))
    arm = poly([(w - wa, C), (w + 4, C), (V + 1, yj - wa * 0.20), (V - 1, yj - wa * 0.20), (V - 1, yj + wa * 0.85)])
    p0 = (V + (w - V) * 0.34, yj + (C - yj) * 0.33)
    wl = wh_for(t * 1.02, p0, (w + 10, 0))
    leg = poly([(p0[0] - wl / 2, p0[1]), (p0[0] + wl / 2, p0[1]), (w + 10, 0), (w + 10 - wl, 0)])
    return U(rect(0, 0, V, C), arm, leg)


def c_L(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    return U(rect(0, 0, V, C), rect(0, 0, C * 0.66, H))


def c_M(sp):
    C, V = sp.C, sp.CV
    w = C * 1.16
    sv = V * 0.94
    t = V * 0.86
    flat = V * sp.apex_w * 0.9
    v, _, _ = _vee(0, w, C, 0, t, t, flat)
    return U(rect(0, 0, sv, C), rect(w - sv, 0, w, C), v)


def c_N(sp):
    C, V = sp.C, sp.CV
    w = C * 0.90
    sv = V * 0.92
    t = V * 0.98
    wd = wh_for(t, (0, C), (w, 0))
    d = poly([(0, C), (wd, C), (w, 0), (w - wd, 0)])
    return U(rect(0, 0, sv, C), rect(w - sv, 0, w, C), d)


def c_O(sp):
    return cap_ring(sp, sp.C * 1.00)


def c_P(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    yb = C * 0.40
    b, _ = flat_bowl(sp, V, C * 0.80, yb - H / 2, C, V, H)
    return U(rect(0, 0, V, C), b)


def c_Q(sp):
    C, V = sp.C, sp.CV
    w = C * 1.00
    o = cap_ring(sp, w)
    # The tail: a straight stroke across the bowl's lower right, from inside the counter to below the baseline,
    # its ends cut level like every straight stroke's.
    tail = para((w * 0.585, C * 0.36), (w * 0.95, -C * 0.115), V * 0.88)
    return U(o, tail)


def c_R(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    yb = C * 0.42
    w = C * 0.79
    b, xm = flat_bowl(sp, V, w, yb - H / 2, C, V, H)
    t = V * 1.0
    top = (xm - 24, yb + H / 2)
    bot = (w + 26, 0)
    wl = wh_for(t, top, bot)
    leg = poly([(top[0] - wl / 2, top[1]), (top[0] + wl / 2, top[1]), (bot[0], 0), (bot[0] - wl, 0)])
    return U(rect(0, 0, V, C), b, leg)


def c_S(sp):
    return g_s(caps(sp), caps=True)


def c_T(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    w = C * 0.84
    return U(rect(0, C - H, w, C), rect(w / 2 - V / 2, 0, w / 2 + V / 2, C))


def c_U(sp):
    C, V, H = sp.C, sp.CV, sp.CH
    w = C * 0.90
    rx = w / 2
    ry0 = rx * 0.98
    bowl = I(ring(rx, ry0, rx, ry0 + sp.OS, V, H, e=sp.e), below(ry0 + 1))
    return U(bowl, rect(0, ry0, V, C), rect(w - V, ry0, w, C))


def c_V(sp):
    C, t = sp.C, sp.CV * sp.diag_t
    w = C * 0.93
    flat = sp.CV * sp.apex_w
    v, _, _ = _vee(0, w, C, 0, t, t * 0.92, flat)
    return v


def c_W(sp):
    c = caps(sp).but(v_w=sp.C * 1.36 / 1.46, V=sp.CV * 0.93)
    return r4.g_w(c)


def c_X(sp):
    c = caps(sp).but(v_w=sp.C * 0.90 / 0.96)
    return r4.g_x(c)


def c_Y(sp):
    return r4.c_Y(sp)


def c_Z(sp):
    c = caps(sp).but(v_w=sp.C * 0.82 / 0.90)
    return r4.g_z(c)


CAPS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"


# --- Figures ----------------------------------------------------------------------------------------------------
# Lining, at cap height, with the capitals' stems and bars a touch lighter (figures sit among lowercase too).

def fig(sp):
    return caps(sp).but(V=sp.CV * 0.95, H=sp.CH * 0.95, CV=sp.CV * 0.95, CH=sp.CH * 0.95)


def f_zero(sp):
    f = fig(sp)
    return o_ring(f, 0, sp.C * 0.78, sp.C, 0, f.V, f.H)


def f_one(sp):
    f = fig(sp)
    C, V = sp.C, f.V
    xs = 150
    # The flag: its top edge runs down to the left from the stem's top right corner, so the stem's head is one
    # slope; it stops on a plumb cut, as the stems do.
    t = f.H * 1.05
    a = math.radians(30)
    d = (-math.cos(a), -math.sin(a))
    n = (math.sin(a) * t, -math.cos(a) * t)
    p0 = (xs + V, C)
    p1 = (p0[0] + d[0] * 600, p0[1] + d[1] * 600)
    flag = poly([p0, p1, (p1[0] + n[0], p1[1] + n[1]), (p0[0] + n[0], p0[1] + n[1])])
    flag = I(flag, I(right_of(xs - 96), left_of(xs + V)))
    return U(rect(xs, 0, xs + V, C - 1), flag)


def f_two(sp):
    f = fig(sp)
    C, V, H = sp.C, f.V, f.H
    w = C * 0.74
    rx, ry = (w - V) / 2, C * 0.27
    cx, yc = w / 2, C + sp.OS - H / 2 - ry
    # A pen stroke from the top bowl's left end, over and down its right side, then straight to the foot.
    a0 = 162
    foot = (V * 0.5, H * 0.5)    # inside the base, so the stroke's end is buried in it
    pts = chain(sarc(cx, yc, rx, ry, a0 + 24, -18, e=sp.e),
                cubic(sarc(cx, yc, rx, ry, -18, -19, e=sp.e)[0], (cx + rx * 0.80, yc - ry * 0.75),
                      (foot[0] + 120, foot[1] + 190), foot))
    p = stroke(pts, V, H)
    p = cut_end(f, p, cx, yc, rx - V / 2, ry - H / 2, a0, "cw", rx=rx + V / 2, ry=ry + H / 2)
    # The run-in past the end crosses the axis, where the cut doesn't reach: the open side below it is empty.
    p = D(p, I(left_of(cx), I(below(yc), above(yc - ry * 0.5))))
    p = I(p, right_of(0))
    return U(p, rect(0, 0, w, H))


def f_three(sp):
    f = fig(sp)
    C, V, H = sp.C, f.V, f.H
    w = C * 0.73
    top, bot = C + sp.OS, -sp.OS
    ym = C * 0.565
    # Two bowls: the upper a little narrower, both open on the left; they meet in a bar pointing left.
    rxt, ryt = (w * 0.93 - V) / 2, (top - ym) / 2 - H / 4
    rxb, ryb = (w - V) / 2, (ym - bot) / 2 - H / 4
    cxt, yct = V / 2 + 4 + rxt + w * 0.05, top - H / 2 - ryt
    cxb, ycb = V / 2 + rxb, bot + H / 2 + ryb
    at, ab = 158, -158
    up = stroke(sarc(cxt, yct, rxt, ryt, at + 24, -90, e=sp.e) + [(w * 0.36, yct - ryt)], V, H)
    lo = stroke([(w * 0.36, ycb + ryb)] + sarc(cxb, ycb, rxb, ryb, 90, ab - 24, e=sp.e), V, H)
    up = cut_end(f, up, cxt, yct, rxt - V / 2, ryt - H / 2, at, "cw", rx=rxt + V / 2, ry=ryt + H / 2)
    lo = cut_end(f, lo, cxb, ycb, rxb - V / 2, ryb - H / 2, ab, "ccw", rx=rxb + V / 2, ry=ryb + H / 2)
    # The run-ins past the ends cross the axes, where the cuts don't reach: the open sides are empty.
    up = D(up, I(left_of(cxt), I(below(yct), above(ym + H * 0.5 + 2))))
    lo = D(lo, I(left_of(cxb), I(above(ycb), below(ym - H * 0.5 - 2))))
    # The bar's left end is cut upright, like a stem's.
    return D(U(up, lo), I(left_of(w * 0.30), I(above(ym - H), below(ym + H))))


def f_four(sp):
    f = fig(sp)
    C, V, H = sp.C, f.V, f.H
    w = C * 0.80
    xs = w - V - 70
    yb = C * 0.20
    t = V * 0.98
    top = (xs + V, C)
    foot = (0, yb + H)
    wd = wh_for(t, top, foot)
    d = poly([(foot[0], foot[1]), (top[0] - wd, top[1]), (top[0], top[1]), (foot[0] + wd, foot[1])])
    return U(rect(xs, 0, xs + V, C), rect(0, yb, w, yb + H), I(d, above(yb)))


def f_five(sp):
    f = fig(sp)
    C, V, H = sp.C, f.V, f.H
    w = C * 0.74
    xv = 26
    yj = C * 0.47
    rx, ry = (w - V) / 2, (yj + H * 0.55 + sp.OS) / 2 - H / 4
    cx, yc = V / 2 + rx + 4, -sp.OS + H / 2 + ry
    ab = -156
    bowl = stroke(sarc(cx, yc, rx, ry, 150, ab - 24, e=sp.e), V, H)
    bowl = cut_end(f, bowl, cx, yc, rx - V / 2, ry - H / 2, ab, "ccw", rx=rx + V / 2, ry=ry + H / 2)
    # The bowl's top-left meets the upright: everything left of the upright's inside edge is the upright's.
    xin = xv + V * 0.92
    bowl = D(bowl, I(left_of(xin), above(yc)))
    # The upright stops level with the counter's edge where the two meet, so the bowl's inside runs on from it.
    yin = I(bowl, I(I(right_of(xin), left_of(xin + 2)), I(above(yc), below(C)))).bounds[1]
    up = poly([(xv, yin), (xin, yin), (xin + 12 * (C - yin) / C, C), (xv + 12 * (C - yin) / C, C)])
    return U(bowl, up, rect(xv + 12, C - H, w - 12, C))


def _six(sp):
    f = fig(sp)
    C, V, H = sp.C, f.V, f.H
    w = C * 0.76
    cx = w / 2
    ryb = C * 0.30
    yc = ryb - sp.OS
    bowl = o_ring(f, 0, w, yc + ryb, yc - ryb, V, H, os_=0)
    # The upright: the upper half of a tall ring round the bowl's own centre, so the two share their widest point
    # on the left; it turns over the top and ends on the right, cut by the face's rule.
    ryt = C + sp.OS - yc
    tall = I(ring(cx, yc, w / 2, ryt, V, H * 1.04, e=sp.e), above(yc))
    a = 40
    tall = cut_end(f, tall, cx, yc, w / 2 - V, ryt - H * 1.04, a, "ccw", rx=w / 2, ry=ryt)
    return U(bowl, tall), w


def f_six(sp):
    return _six(sp)[0]


def f_nine(sp):
    p, w = _six(sp)
    return rot180(p, w, sp.C)


def f_seven(sp):
    f = fig(sp)
    C, V, H = sp.C, f.V, f.H
    w = C * 0.72
    t = V * 0.98
    top = (w, C - H)
    foot = (w * 0.30, 0)
    wd = wh_for(t, top, foot)
    d = poly([(foot[0], 0), (foot[0] + wd, 0), (w, C - H + 1), (w - wd, C - H + 1)])
    return U(rect(0, C - H, w, C), d)


def f_eight(sp):
    f = fig(sp)
    C, V, H = sp.C, f.V, f.H
    w = C * 0.76
    ym = C * 0.555
    hm = H * 0.9
    wt = w * 0.88
    lo = o_ring(f, 0, w, ym + hm / 2, 0, V, hm)
    up = o_ring(f, (w - wt) / 2, wt, C, ym - hm / 2, V * 0.94, hm)
    return U(lo, up)


FIGS = {"zero": ("0", f_zero), "one": ("1", f_one), "two": ("2", f_two), "three": ("3", f_three),
        "four": ("4", f_four), "five": ("5", f_five), "six": ("6", f_six), "seven": ("7", f_seven),
        "eight": ("8", f_eight), "nine": ("9", f_nine)}


# --- Punctuation and symbols ------------------------------------------------------------------------------------

def _d(sp):
    return sp.V * sp.dot_k


def p_period(sp):
    return r4.p_period(sp)


def p_comma(sp):
    return r4.p_comma(sp)


def p_colon(sp):
    d = _d(sp)
    return U(dot(sp, d / 2, d / 2, d), dot(sp, d / 2, sp.X - d / 2, d))


def p_semicolon(sp):
    d = _d(sp)
    return U(r4.p_comma(sp), dot(sp, d / 2, sp.X - d / 2, d))


def p_exclam(sp):
    d = _d(sp)
    C = sp.C
    wt, wb = sp.CV * 0.98, sp.CV * 0.70
    cx = d / 2
    st = poly([(cx - wb / 2, C * 0.30), (cx + wb / 2, C * 0.30), (cx + wt / 2, C), (cx - wt / 2, C)])
    return U(st, dot(sp, cx, d / 2, d))


def p_question(sp):
    C, V, H = sp.C, sp.CV * 0.95, sp.CH * 0.95
    d = _d(sp)
    w = C * 0.64
    rx, ry = (w - V) / 2, C * 0.25
    cx, yc = w / 2, C + sp.OS - H / 2 - ry
    xs = w * 0.44
    a0 = 160
    pts = chain(sarc(cx, yc, rx, ry, a0 + 24, -40, e=sp.e),
                cubic(sarc(cx, yc, rx, ry, -40, -41, e=sp.e)[0], (cx + rx * 0.35, yc - ry * 1.05),
                      (xs, yc - ry * 0.85), (xs, C * 0.42)),
                line((xs, C * 0.42), (xs, C * 0.29)))
    p = stroke(pts, V, H)
    f = caps(sp).but(V=V, H=H)
    p = cut_end(f, p, cx, yc, rx - V / 2, ry - H / 2, a0, "cw", rx=rx + V / 2, ry=ry + H / 2)
    # As the 2's: the run-in past the end crosses the axis, and the open side below it is empty.
    p = D(p, I(left_of(cx), I(below(yc), above(yc - ry * 0.5))))
    p = I(p, above(C * 0.30))
    return U(p, dot(sp, xs, d / 2, d))


def _wedge(sp, x, top, h):
    """A straight quote: a stroke tapering to its foot."""
    wt, wb = sp.V * 0.86, sp.V * 0.58
    return poly([(x - wb / 2, top - h), (x + wb / 2, top - h), (x + wt / 2, top), (x - wt / 2, top)])


def p_quotesingle(sp):
    return _wedge(sp, sp.V * 0.43, sp.C, sp.C * 0.36)


def p_quotedbl(sp):
    g = sp.V * 0.86 + 60
    return U(_wedge(sp, sp.V * 0.43, sp.C, sp.C * 0.36), _wedge(sp, sp.V * 0.43 + g, sp.C, sp.C * 0.36))


def _comma_at(sp, y):
    """The comma, raised so its head's top meets y."""
    from geo import remap
    d = _d(sp)
    return remap(r4.p_comma(sp), lambda a: (a[0], a[1] + y - d))


def p_quoteright(sp):
    return _comma_at(sp, sp.C)


def p_quoteleft(sp):
    d = _d(sp)
    q = _comma_at(sp, sp.C)
    b = q.bounds
    return rot180(q, b[0] + b[2], b[1] + b[3])


def p_quotedblright(sp):
    from geo import remap
    q = p_quoteright(sp)
    g = _d(sp) + 52
    return U(q, remap(q, lambda a: (a[0] + g, a[1])))


def p_quotedblleft(sp):
    from geo import remap
    q = p_quoteleft(sp)
    g = _d(sp) + 52
    return U(q, remap(q, lambda a: (a[0] + g, a[1])))


def _dash_y(sp):
    return sp.X * 0.47


def p_hyphen(sp):
    h = sp.H * 0.92
    y = _dash_y(sp)
    return rect(0, y - h / 2, 270, y + h / 2)


def p_endash(sp):
    h = sp.H * 0.92
    y = _dash_y(sp)
    return rect(0, y - h / 2, 500, y + h / 2)


def p_emdash(sp):
    h = sp.H * 0.92
    y = _dash_y(sp)
    return rect(0, y - h / 2, 920, y + h / 2)


def _paren(sp):
    """The left parenthesis: a crescent, thick at its middle, its ends cut level."""
    top, bot = sp.C + 90, -150
    yc, ry = (top + bot) / 2, (top - bot) / 2
    t = sp.CV * 0.88
    rx = 260
    outer = se(rx, yc, rx, ry * 1.06, 2.0)
    inner = se(rx + t, yc, rx + 8, ry * 1.12, 2.0)
    p = I(D(outer, inner), I(left_of(rx * 0.86), I(above(bot), below(top))))
    return p


def p_parenleft(sp):
    return _paren(sp)


def p_parenright(sp):
    p = _paren(sp)
    b = p.bounds
    return mirror(p, b[0] + b[2])


def p_bracketleft(sp):
    top, bot = sp.C + 90, -150
    V, H = sp.CV * 0.86, sp.CH * 0.86
    return U(rect(0, bot, V, top), rect(0, top - H, V + 130, top), rect(0, bot, V + 130, bot + H))


def p_bracketright(sp):
    p = p_bracketleft(sp)
    b = p.bounds
    return mirror(p, b[0] + b[2])


def p_braceleft(sp):
    """{: the bracket's height, a pen stroke that turns in off each end and comes to a point at the middle."""
    top, bot = sp.C + 90, -150
    V, H = sp.CV * 0.78, sp.CH * 0.78
    yc = (top + bot) / 2
    xs, w = 96, 230
    half = chain(cubic((w + 40, top - H / 2), (xs + 30, top - H / 2), (xs, top - H * 0.9), (xs, top - H * 1.6)),
                 line((xs, top - H * 1.6), (xs, yc + 120)),
                 cubic((xs, yc + 120), (xs, yc + 40), (xs - 40, yc), (-20, yc)))
    up = stroke(half, V, H)
    p = U(up, flipv(up, 2 * yc))
    return I(p, I(right_of(0), left_of(w)))


def p_braceright(sp):
    p = p_braceleft(sp)
    b = p.bounds
    return mirror(p, b[0] + b[2])


def p_slash(sp):
    t = sp.V * 0.92
    return para((420, sp.C + 40), (0, -120), t)


def p_backslash(sp):
    p = p_slash(sp)
    b = p.bounds
    return mirror(p, b[0] + b[2])


def p_bar(sp):
    return rect(0, -150, sp.V * 0.80, sp.C + 90)


def p_underscore(sp):
    return rect(0, -150, 500, -150 + sp.H * 0.9)


def p_plus(sp):
    h = sp.H * 0.95
    y = sp.C * 0.42
    s = 520
    return U(rect(0, y - h / 2, s, y + h / 2), rect(s / 2 - h / 2, y - s / 2, s / 2 + h / 2, y + s / 2))


def p_equal(sp):
    h = sp.H * 0.92
    y = sp.C * 0.42
    g = 96
    return U(rect(0, y + g / 2, 500, y + g / 2 + h), rect(0, y - g / 2 - h, 500, y - g / 2))


def p_multiply(sp):
    t = sp.H * 1.0
    y = sp.C * 0.42
    s = 380
    a = bar_stroke((0, y - s / 2), (s, y + s / 2), t)
    b = bar_stroke((0, y + s / 2), (s, y - s / 2), t)
    return U(a, b)


def p_less(sp):
    t = sp.H * 1.02
    y = sp.C * 0.42
    w, h = 440, 460
    a = bar_stroke((w, y + h / 2), (t * 0.3, y), t)
    b = bar_stroke((t * 0.3, y), (w, y - h / 2), t)
    p = U(a, b)
    return I(p, I(right_of(0), left_of(w)))


def p_greater(sp):
    p = p_less(sp)
    b = p.bounds
    return mirror(p, b[0] + b[2])


def p_asterisk(sp):
    t = sp.H * 0.95
    cx, cy = 230, sp.C - 210
    L = 210
    spokes = []
    for k in range(5):
        a = math.radians(90 + k * 72)
        spokes.append(bar_stroke((cx, cy), (cx + L * math.cos(a), cy + L * math.sin(a)), t))
    return U(*spokes)


def p_periodcentered(sp):
    d = _d(sp)
    return dot(sp, d / 2, _dash_y(sp), d)


def p_bullet(sp):
    d = _d(sp) * 1.5
    return dot(sp, d / 2, _dash_y(sp) + 20, d)


def p_ellipsis(sp):
    d = _d(sp)
    g = d + 70
    return U(*[dot(sp, d / 2 + g * k, d / 2, d) for k in range(3)])


def p_arrowright(sp):
    t = sp.H * 0.95
    y = sp.C * 0.42
    w = 760
    head = 250
    shaft = rect(0, y - t / 2, w - t * 0.5, y + t / 2)
    a = bar_stroke((w - head, y + head), (w - t * 0.45, y), t)
    b = bar_stroke((w - t * 0.45, y), (w - head, y - head), t)
    tip = I(U(a, b), left_of(w))
    return U(shaft, tip)


def p_arrowleft(sp):
    p = p_arrowright(sp)
    b = p.bounds
    return mirror(p, b[0] + b[2])


def _tilde(sp, y, w=500):
    amp = 52
    pts = cubic((0, y - amp * 0.3), (w * 0.28, y + amp * 2.4), (w * 0.72, y - amp * 2.4), (w, y + amp * 0.3))
    return stroke(pts, sp.H * 0.95, sp.H * 0.95)


def p_approxequal(sp):
    y = sp.C * 0.42
    return U(_tilde(sp, y + 80), _tilde(sp, y - 80))


def p_numbersign(sp):
    C = sp.C
    t = sp.CV * 0.80
    h = sp.CH * 0.86
    w = 600
    sl = math.tan(math.radians(10))
    v1 = para((235 + 0.9 * C * sl, C * 0.95), (235, 0), t)
    v2 = para((455 + 0.9 * C * sl, C * 0.95), (455, 0), t)
    v = I(U(v1, v2), below(C * 0.95))
    return U(v, rect(80, C * 0.62, w + 60, C * 0.62 + h), rect(40, C * 0.27, w + 20, C * 0.27 + h))


def p_percent(sp):
    C = sp.C
    f = caps(sp).but(V=sp.CV * 0.66, H=sp.CH * 0.66)
    w0 = 290
    h0 = C * 0.44
    o1 = o_ring(f, 0, w0, C, C - h0, f.V, f.H, os_=6)
    o2 = o_ring(f, 470, w0, h0, 0, f.V, f.H, os_=6)
    s = para((620, C), (140, 0), sp.CV * 0.72)
    return U(o1, o2, s)


def p_dollar(sp):
    s = c_S(sp)
    b = s.bounds
    cx = (b[0] + b[2]) / 2
    t = sp.CV * 0.58
    line_ = U(rect(cx - t / 2, sp.C - 20, cx + t / 2, sp.C + 100), rect(cx - t / 2, -100, cx + t / 2, 20))
    return U(s, line_)


def p_ampersand(sp):
    """&: two pen strokes on one centreline. The first rises from the tail's level end on the baseline, up and left
    into the upper loop and round it; the second carries on from the loop down across the first into the lower
    bowl, round its foot and up into the short arm, whose end is cut on the face's slant."""
    V, H = sp.CV * 0.95, sp.CH * 0.95
    top, bot = sp.C + sp.OS - H / 2, -sp.OS + H / 2     # the centreline's top and bottom
    c1 = cubic((640, 0), (520, 150), (300, 360), (214, 476))
    c2 = cubic((214, 476), (150, 560), (168, top), (282, top))
    c3 = cubic((282, top), (392, top), (452, 548), (372, 470))
    c4 = cubic((372, 470), (296, 398), (70, 330), (70, 196))
    c5 = cubic((70, 196), (70, 90), (156, bot), (290, bot))
    c6 = cubic((290, bot), (440, bot), (560, 150), (596, 330))
    a = stroke(chain(c1, c2, c3), V, H, cut0=0)
    # The second starts back along the loop, so the two strokes' ends lie inside each other.
    b = stroke(chain(c3[-40:], c4, c5, c6), V, H, cut1=sp.slant)
    return U(a, b)


def p_at(sp):
    """@: a smaller single-storey a inside a ring. The a's stem runs down into a hook that turns up into the ring's
    right side; the ring goes on round over the top and ends under the a, cut on the face's slant."""
    from geo import remap
    sp2 = sp.but(X=420, V=sp.V * 0.86, H=sp.H * 0.86, o_w=sp.o_w * 0.84, OS=6)
    a = r4.g_a(sp2)
    ab = a.bounds
    tv, th = sp.V * 0.64, sp.H * 0.64
    Rx, Ry = 430, 432
    cx, cy = Rx, 274
    xr = cx + Rx * 0.40          # the a's stem's right edge
    ybot = cy - (ab[3] - ab[1]) / 2
    a = remap(a, lambda p: (p[0] + xr - ab[2], p[1] + ybot - ab[1]))
    o = ring(cx, cy, Rx, Ry, tv, th, e=sp.e)
    o = cut_end(sp, o, cx, cy, Rx - tv, Ry - th, -70, "cw")
    # The hook leaves the stem at the stem's full width and thins to the ring's by the time it meets it.
    xh = cx + Rx - tv / 2
    xc = xr - sp2.V / 2
    hook = stroke(cubic((xc, ybot + 100), (xc, ybot - 80), (xh, ybot - 90), (xh, cy)), sp2.V, th,
                  taper1=(tv / sp2.V, 420))
    return U(a, o, hook)


PUNCT = {
    "period": (".", p_period), "comma": (",", p_comma), "colon": (":", p_colon), "semicolon": (";", p_semicolon),
    "exclam": ("!", p_exclam), "question": ("?", p_question),
    "quotesingle": ("'", p_quotesingle), "quotedbl": ('"', p_quotedbl),
    "quoteleft": ("‘", p_quoteleft), "quoteright": ("’", p_quoteright),
    "quotedblleft": ("“", p_quotedblleft), "quotedblright": ("”", p_quotedblright),
    "hyphen": ("-", p_hyphen), "endash": ("–", p_endash), "emdash": ("—", p_emdash),
    "parenleft": ("(", p_parenleft), "parenright": (")", p_parenright),
    "bracketleft": ("[", p_bracketleft), "bracketright": ("]", p_bracketright),
    "braceleft": ("{", p_braceleft), "braceright": ("}", p_braceright),
    "slash": ("/", p_slash), "backslash": ("\\", p_backslash), "bar": ("|", p_bar), "underscore": ("_", p_underscore),
    "plus": ("+", p_plus), "equal": ("=", p_equal), "multiply": ("×", p_multiply),
    "less": ("<", p_less), "greater": (">", p_greater), "asterisk": ("*", p_asterisk),
    "periodcentered": ("·", p_periodcentered), "bullet": ("•", p_bullet), "ellipsis": ("…", p_ellipsis),
    "arrowright": ("→", p_arrowright), "arrowleft": ("←", p_arrowleft),
    "approxequal": ("≈", p_approxequal), "numbersign": ("#", p_numbersign), "percent": ("%", p_percent),
    "dollar": ("$", p_dollar), "ampersand": ("&", p_ampersand), "at": ("@", p_at),
}


# --- The set ----------------------------------------------------------------------------------------------------

def glyphs(sp):
    out = {}
    for c in r4.LOWER:
        out[c] = (ord(c), drop_specks(r4.glyph(sp, c)))
    for c in CAPS:
        out[c] = (ord(c), drop_specks(globals()["c_" + c](sp)))
    for name, (ch, fn) in FIGS.items():
        out[name] = (ord(ch), drop_specks(fn(sp)))
    for name, (ch, fn) in PUNCT.items():
        out[name] = (ord(ch), drop_specks(fn(sp)))
    return out


# --- Spacing and kerning ----------------------------------------------------------------------------------------

# Sides for everything not spaced by area (the letters and figures are), in font units.
SIDES = {
    "period": (52, 52), "comma": (46, 52), "colon": (56, 56), "semicolon": (48, 56), "exclam": (62, 62),
    "question": (40, 52), "quotesingle": (56, 56), "quotedbl": (56, 56), "quoteleft": (50, 54),
    "quoteright": (54, 50), "quotedblleft": (50, 54), "quotedblright": (54, 50),
    "hyphen": (44, 44), "endash": (30, 30), "emdash": (40, 40),
    "parenleft": (70, 26), "parenright": (26, 70), "bracketleft": (76, 30), "bracketright": (30, 76),
    "braceleft": (50, 30), "braceright": (30, 50),
    "slash": (8, 8), "backslash": (8, 8), "bar": (90, 90), "underscore": (10, 10),
    "plus": (52, 52), "equal": (52, 52), "multiply": (70, 70), "less": (56, 56), "greater": (56, 56),
    "asterisk": (40, 40), "periodcentered": (64, 64), "bullet": (64, 64), "ellipsis": (52, 52),
    "arrowright": (52, 52), "arrowleft": (52, 52), "approxequal": (52, 52), "numbersign": (28, 28),
    "percent": (44, 44), "dollar": (40, 40), "ampersand": (44, 36), "at": (52, 52),
}

QUOTES_R = ["quoteright", "quotedblright", "quotesingle", "quotedbl"]
STOPS = ["comma", "period"]
KERN_FULL = [
    ("A", list("TVWY"), -54), ("A", list("vwy"), -28), ("A", QUOTES_R, -60), ("A", ["O", "C", "G", "Q"], -12),
    ("T", ["A"], -54), ("T", list("aceosgq"), -64), ("T", list("mnpruvwxyz"), -48), ("T", STOPS, -80),
    ("T", ["hyphen", "endash"], -40), ("T", ["colon", "semicolon"], -30),
    ("V", ["A"], -54), ("V", list("aceosgq"), -48), ("V", STOPS, -80), ("V", ["O", "C", "G", "Q"], -10),
    ("W", ["A"], -38), ("W", list("aceosgq"), -34), ("W", STOPS, -60),
    ("Y", ["A"], -64), ("Y", ["O", "C", "G", "Q"], -18),
    ("L", list("TVWY"), -76), ("L", QUOTES_R, -96), ("L", list("vwy"), -30), ("L", ["O", "C", "G", "Q"], -14),
    ("P", ["A"], -44), ("P", STOPS, -104), ("P", list("aceo"), -20),
    ("F", ["A"], -38), ("F", STOPS, -84), ("F", list("aceo"), -22),
    ("K", list("Ooeacq"), -22), ("R", list("TVWY"), -16), ("R", list("oea"), -10),
    ("O", list("AVWXY"), -12), ("O", ["T"], -14), ("D", list("AVWY"), -12), ("D", ["T"], -14),
    ("quoteleft", ["A"], -54), ("quotedblleft", ["A"], -54),
    ("seven", STOPS, -64), ("seven", ["four"], -34), ("one", ["one"], -10),
    ("f", QUOTES_R, 24), ("r", ["a", "o", "e", "c"], -6),
]

FACE = r6.SPECS["f2"].but(name="Starhop", figures=set(FIGS), fig_floor=30, sides=SIDES, kern=KERN_FULL)


if __name__ == "__main__":
    import os
    import build4
    here = os.path.dirname(os.path.abspath(__file__))
    build4.build("starhop", {"starhop": FACE}, glyph_fn=glyphs, family="Starhop", ps="Starhop-Semibold",
                 out=os.path.join(here, "fonts"), style="Semibold", version="1.0")
