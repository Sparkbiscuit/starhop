"""Round 4's directions for Starhop Display, built by contour (geo.py). One builder; each direction is a Spec, and
every letter in a direction follows that Spec's one rule for rounds, joins, stems, terminals and diagonals.

Terminals: a round's free end is cut by one rule per face, applied by `cut_end` everywhere (c, e, r, f, j, g, t, a,
s): along the radius (square across the stroke), upright, or level; a serif face can finish its ends in a ball.
"""
import math
from geo import (se, rect, poly, U, D, I, above, below, right_of, left_of, ring, sector, diag, wh_for, bowl, rot180,
                 stroke, drop_specks, pt_on, hp)
from pen import cubic, sarc, chain


class Spec:
    def __init__(self, name, **kw):
        self.name = name
        d = dict(
            X=500, C=700, ASC=740, DESC=-220, OS=10, OA=8,
            V=116, H=100, CV=128, CH=110,             # stems and rounds' thin parts, lowercase and capitals
            e=2.0,                                     # the rounds' superellipse exponent
            o_w=540, n_w=452, bowl_k=0.97,            # o's width, n's width, a bowl's width against the o
            arch_cy=0.5, kappa=40, into=0.5,           # n's arch: centre height (of X), join thinning
            a_single=True, a_w=0.95, a_term=152, a_bowl=0.60,
            term="radial", c_open=40, e_open=-38,      # the terminal rule; c's and e's openings (degrees)
            r_term=58, j_term=-140, f_term=32, s_term=None,
            bar_l=70, bar_r=120, t_top=640, t_hook=False, t_term=-34,
            ball=0.0, s_ball=0.72, t_ball=False,       # ball terminals' diameter against V (0: none); the s's smaller
            diag_t=1.0, diag_thin=1.0,                # diagonals' thickness against V: the heavy and the light
            apex="point", apex_ov=12, apex_w=0.0,
            serif=None,                                # (reach, thickness, bracket): slab serifs
            dot="round", dot_k=1.25,
            s_w=0.80, v_w=470, k_w=450,
            sb=60, csb=70,                             # display spacing: n's and H's sidebearings
            adjust={}, kern=[],
            rnd=4, slant=24,                           # the round it's built for; the slant rule's angle
            lean="blade",                              # slant: "blade", every cut rising right; "radius", each cut
                                                       # leaning the way its end's radius does (lower right falls)
            hook_w=0.62,                               # the t's foot and the j's tail, against n's width
            a_bowl_w=None,                             # a single-storey a's bowl against the o (None: the d's)
            floor=None,                                # the least side any letter gets, inside its zone (None: no floor)
        )
        d.update(kw)
        self.__dict__.update(d)

    def but(self, **kw):
        s = Spec(self.name)
        s.__dict__.update(self.__dict__)
        s.__dict__.update(kw)
        return s


# --- Stems and serifs -------------------------------------------------------------------------------------------

def stem(sp, x, y0, y1, w=None, head="L", foot="LR"):
    """A stem from y0 up to y1. head/foot: which sides take a serif there (a serif face only); None for a join."""
    w = w or sp.V
    parts = [rect(x, y0, x + w, y1)]
    if sp.serif:
        r, h, br = sp.serif
        if foot:
            parts.append(serif(x, x + w, y0, r, h, br, up=True, sides=foot))
        if head:
            parts.append(serif(x, x + w, y1, r, h, br, up=False, sides=head))
    return U(*parts)


def serif(x0, x1, y, r, h, br, up=True, sides="LR"):
    """A slab at a stem end, r out on each side named, h thick, curving into the stem through a bracket of
    radius br."""
    s = 1 if up else -1
    xl = x0 - (r if "L" in sides else 0)
    xr = x1 + (r if "R" in sides else 0)
    parts = [rect(xl, min(y, y + s * h), xr, max(y, y + s * h))]
    yb = y + s * h
    for side, xe in (("L", x0), ("R", x1)):
        if side not in sides:
            continue
        d = -1 if side == "L" else 1
        sq = rect(min(xe, xe + d * br), min(yb, yb + s * br), max(xe, xe + d * br), max(yb, yb + s * br))
        parts.append(D(sq, se(xe + d * br, yb + s * br, br, br, 2.0, n=120)))
    return U(*parts)


def slab_on(sp, x0, x1, y, up):
    """A serif across a diagonal's end (from x0 to x1 at y), reaching out both sides."""
    if not sp.serif:
        return None
    r, h, br = sp.serif
    return serif(x0, x1, y, r * 0.9, h, br * 0.7, up=up, sides="LR")


# --- Terminals --------------------------------------------------------------------------------------------------

def _axis_below(a):
    return 180 * math.floor(a / 180)


def _axis_above(a):
    return 180 * math.ceil(a / 180)


def cut_end(sp, p, cx, cy, rxi, ryi, ang, body, rx=None, ry=None, rule=None):
    """Cuts a round's free end at `ang` (degrees round the centre (cx, cy)). body: 'ccw' if the letter carries on
    counterclockwise from the end, 'cw' if clockwise. rxi, ryi: the counter's radii (an upright or level cut must
    cross the counter). With ball terminals, a ball sits in the end, against the outside of the round."""
    rule = rule or sp.term
    a0, a1 = (_axis_below(ang), ang) if body == "ccw" else (ang, _axis_above(ang))
    if a0 == a1:
        return p
    if rule == "radial":
        cut = sector(cx, cy, a0, a1)
    else:
        ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        side_x = right_of(cx) if ca > 0 else left_of(cx)
        half = above(cy) if sa > 0 else below(cy)
        if rule == "vertical":
            xcut = cx + rxi * ca
            cut = I(right_of(xcut) if ca > 0 else left_of(xcut), half)
        elif rule == "slant":
            # Every end on one line at sp.slant degrees, the t's top's angle: one blade's angle for the whole face.
            # The line leaves the counter where the level cut would, so the face always starts at the inner edge
            # and runs out across the stroke.
            yp = cy + ryi * sa
            u = min(abs(yp - cy) / ryi, 0.999)
            xp = cx + math.copysign(rxi * (1 - u ** sp.e) ** (1 / sp.e), ca)
            # The side to cut away: the way the stroke would run on past its end.
            t = (sa, -ca) if body == "ccw" else (-sa, ca)
            far = (xp + 200 * t[0], yp + 200 * t[1])
            # The cut's own edge stands a little inside the counter, so it never leaves a step on the stroke.
            beyond = right_of(xp - 24) if ca > 0 else left_of(xp + 24)
            # "radius": an end on the lower right (or upper left) leans the other way, so the c and the e cut their
            # lower ends across the stroke instead of along it, and the s keeps its turn symmetry.
            slant = sp.slant if sp.lean == "blade" or sa * ca >= 0 else -sp.slant
            cut = I(I(beyond, half), hp((xp, yp), slant, far))
        else:
            ycut = cy + ryi * sa
            cut = I(side_x, I(above(min(cy, ycut)), below(max(cy, ycut))))
    q = D(p, cut)
    if sp.ball and rx:
        rb = sp.ball * sp.V / 2
        bx, by = pt_on(cx, cy, rx - rb, ry - rb, ang, e=2.0)
        q = U(q, se(bx, by, rb, rb, 2.0, n=120))
    return q


# --- Rounds -----------------------------------------------------------------------------------------------------

def o_ring(sp, x0, w, top, bot, tv, th, os_=None):
    os_ = sp.OS if os_ is None else os_
    return ring(x0 + w / 2, (top + bot) / 2, w / 2, (top - bot) / 2 + os_, tv, th, e=sp.e)


def bowl_letter(sp, side, stem_y0, stem_y1, head="L", foot="LR", w_bowl=None):
    """b, d, p, q, a, g: a round meeting a stem. side 'R': stem right (d, q, a, g); 'L': stem left (b, p)."""
    V, H = sp.V, sp.H
    wb = w_bowl or sp.o_w * sp.bowl_k
    cy = sp.X / 2
    ry = sp.X / 2 + sp.OS
    if side == "R":
        xs = wb - sp.into * V
        b = bowl(0, xs, "R", cy, ry, V, H, V, kappa=sp.kappa, into=sp.into, e=sp.e)
        return U(b, stem(sp, xs, stem_y0, stem_y1, head=head, foot=foot)), xs
    xs = V
    b = bowl(V + wb - sp.into * V, xs, "L", cy, ry, V, H, V, kappa=sp.kappa, into=sp.into, e=sp.e)
    return U(b, stem(sp, 0, stem_y0, stem_y1, head=head, foot=foot)), 0


def arch(sp, xl, w, yc=None, V=None, H=None, right_to=0, foot="LR", into=None, kappa=None):
    """n's shoulder: from the stem whose left edge is xl, over the top, down a right stem to right_to. The top half
    of a bowl with its stem on the left. Returns (shape, centre x, centre y, outer ry)."""
    V = V or sp.V
    H = H or sp.H
    into = sp.into if into is None else into
    kappa = sp.kappa if kappa is None else kappa
    yc = sp.X * sp.arch_cy if yc is None else yc
    ry = sp.X + sp.OA - yc
    xs = xl + V
    xr = xl + w
    b = I(bowl(xr, xs, "L", yc, ry, V, H, V, kappa=kappa, into=into, e=sp.e), above(yc))
    cx = (xl + V * (1 - into) + xr) / 2
    if right_to is None:
        return b, cx, yc, ry
    rs = stem(sp, xr - V, right_to, yc + 1, w=V, head=None, foot=foot)
    return U(b, rs), cx, yc, ry


def hook(sp, side, x_stem, w, yc, ry, half, term, V=None):
    """A stem's end turning into a curve: f's top, j's and g's tails, t's foot, a's top. The stem's outer edge runs
    on into the curve. side 'L': the stem is on the curve's left; 'R': on its right. half: 'top' or 'bottom'."""
    V = V or sp.V
    tv = (V + sp.H) / 2
    if side == "L":
        b = bowl(x_stem + w, x_stem + V, "L", yc, ry, tv, sp.H, V, kappa=0, into=1.0, e=sp.e)
        cx = x_stem + w / 2
    else:
        b = bowl(x_stem + V - w, x_stem, "R", yc, ry, tv, sp.H, V, kappa=0, into=1.0, e=sp.e)
        cx = x_stem + V - w / 2
    b = I(b, above(yc)) if half == "top" else I(b, below(yc))
    body = "ccw" if (side == "L") == (half == "top") else "cw"
    rxi, ryi = w / 2 - tv, ry - sp.H
    return cut_end(sp, b, cx, yc, rxi, ryi, term, body, rx=w / 2, ry=ry)


# --- Lowercase -------------------------------------------------------------------------------------------------

def g_o(sp):
    return o_ring(sp, 0, sp.o_w, sp.X, 0, sp.V, sp.H)


def g_n(sp, asc=False):
    top = sp.ASC if asc else sp.X
    a, *_ = arch(sp, 0, sp.n_w)
    return U(stem(sp, 0, 0, top), a)


def g_h(sp):
    return g_n(sp, asc=True)


def g_m(sp):
    V = sp.V * 0.95
    w1 = sp.n_w * 0.80
    a1, *_ = arch(sp, 0, w1, V=V)
    a2, *_ = arch(sp, w1 - V, w1, V=V)
    return U(stem(sp, 0, 0, sp.X, w=V), a1, a2)


def g_u(sp):
    a, *_ = arch(sp, 0, sp.n_w, foot="L" if sp.serif else "LR")
    n = U(stem(sp, 0, 0, sp.X, head="L", foot=None), a)
    u = rot180(n, sp.n_w, sp.X)
    if sp.serif:
        # Heads on both stems (left side), a spur at the right foot.
        r, h, br = sp.serif
        u = U(u, serif(0, sp.V, sp.X, r, h, br, up=False, sides="L"),
              serif(sp.n_w - sp.V, sp.n_w, 0, r, h, br, up=True, sides="R"))
    return u


def g_r(sp):
    w = sp.n_w * 0.90
    a, cx, yc, ry = arch(sp, 0, w, right_to=None)
    rx = (w - sp.V * (1 - sp.into)) / 2
    a = cut_end(sp, a, cx, yc, rx - sp.V, ry - sp.H, sp.r_term, "ccw", rx=rx, ry=ry)
    return U(stem(sp, 0, 0, sp.X), a)


def g_c(sp):
    w = sp.o_w * 0.93
    p = o_ring(sp, 0, w, sp.X, 0, sp.V, sp.H)
    cx, cy, rx, ry = w / 2, sp.X / 2, w / 2, sp.X / 2 + sp.OS
    p = cut_end(sp, p, cx, cy, rx - sp.V, ry - sp.H, sp.c_open, "ccw", rx=rx, ry=ry)
    return cut_end(sp.but(ball=0), p, cx, cy, rx - sp.V, ry - sp.H, -sp.c_open, "cw")


def g_e(sp):
    w = sp.o_w * 0.97
    p = o_ring(sp, 0, w, sp.X, 0, sp.V, sp.H)
    cx, cy, rx, ry = w / 2, sp.X / 2, w / 2, sp.X / 2 + sp.OS
    hb = sp.H * 0.92
    yb = cy + 18
    p = cut_end(sp.but(ball=0), p, cx, cy, rx - sp.V, ry - sp.H, sp.e_open, "cw")
    # The opening runs up to the bar.
    p = D(p, I(right_of(cx + (rx - sp.V) * 0.2), I(below(yb - hb / 2), above(cy - 2))))
    bar = I(rect(sp.V * 0.5, yb - hb / 2, w, yb + hb / 2), se(cx, cy, rx - 1, ry, sp.e))
    return U(p, bar)


def g_d(sp):
    return bowl_letter(sp, "R", 0, sp.ASC, foot="R")[0]


def g_b(sp):
    return bowl_letter(sp, "L", 0, sp.ASC, foot=None)[0]


def g_q(sp):
    return bowl_letter(sp, "R", sp.DESC, sp.X, head=None)[0]


def g_p(sp):
    return bowl_letter(sp, "L", sp.DESC, sp.X)[0]


def g_a(sp):
    if sp.a_single:
        wb = sp.o_w * sp.a_bowl_w if sp.a_bowl_w else None
        return bowl_letter(sp, "R", 0, sp.X, head=None, foot="R", w_bowl=wb)[0]
    V, H, X = sp.V, sp.H, sp.X
    w = sp.n_w * sp.a_w
    xs = w - V
    ry_t = X * 0.31
    yc_t = X + sp.OS - ry_t
    hk = hook(sp, "R", xs, w * 0.96, yc_t, ry_t, "top", sp.a_term)
    st = stem(sp, xs, 0, yc_t + 1, head=None, foot="R")
    bh = X * sp.a_bowl
    b = bowl(0, xs, "R", (bh - sp.OS) / 2, (bh + sp.OS) / 2, V * 0.96, H * 0.95, V, kappa=sp.kappa, into=sp.into, e=sp.e)
    return U(hk, st, b)


def dot(sp, cx, cy, d):
    if sp.dot == "round":
        return se(cx, cy, d / 2, d / 2, 2.0)
    if sp.dot == "squircle":
        return se(cx, cy, d / 2, d / 2, sp.e)
    return rect(cx - d * 0.45, cy - d * 0.45, cx + d * 0.45, cy + d * 0.45)


def g_i(sp):
    return U(stem(sp, 0, 0, sp.X), dot(sp, sp.V / 2, sp.X + 190, sp.V * sp.dot_k))


def g_l(sp):
    return stem(sp, 0, 0, sp.ASC)


def g_j(sp):
    V = sp.V
    w = sp.n_w * sp.hook_w
    ry = 190
    yc = sp.DESC + ry - sp.OS
    b = hook(sp, "R", w - V, w, yc, ry, "bottom", sp.j_term)
    st = stem(sp, w - V, yc - 1, sp.X, foot=None)
    return U(b, st, dot(sp, w - V / 2, sp.X + 190, sp.V * sp.dot_k))


def g_g(sp):
    p, xs = bowl_letter(sp, "R", 0, sp.X, head="R" if sp.serif else None, foot=None)
    w = (xs + sp.V) * 0.86
    ry = 200
    yc = sp.DESC + ry - sp.OS
    b = hook(sp, "R", xs, w, yc, ry, "bottom", sp.j_term)
    st = stem(sp, xs, yc - 1, 2, head=None, foot=None)
    return U(p, b, st)


def g_f(sp):
    V = sp.V
    w = sp.n_w * 0.70
    ry = 190
    yc = sp.ASC - ry + sp.OA
    x0 = sp.bar_l
    b = hook(sp, "L", x0, w, yc, ry, "top", sp.f_term)
    st = stem(sp, x0, 0, yc + 1, head=None)
    bar = rect(0, sp.X - sp.H * 0.9, x0 + V + sp.bar_r, sp.X)
    return U(b, st, bar)


def g_t(sp):
    V = sp.V
    x0 = sp.bar_l
    bar = rect(0, sp.X - sp.H * 0.9, x0 + V + sp.bar_r, sp.X)
    if sp.t_hook:
        # The stem's top cut on a slant, its foot turning right into a hook.
        drop = V * math.tan(math.radians(sp.slant)) if sp.term == "slant" else 60
        top = poly([(x0, sp.t_top - drop), (x0 + V, sp.t_top), (x0 + V, sp.X - 10), (x0, sp.X - 10)])
        w = sp.n_w * sp.hook_w
        ry = 180
        b = hook(sp if sp.t_ball else sp.but(ball=0), "L", x0, w, ry - sp.OS, ry, "bottom", sp.t_term)
        st = stem(sp, x0, ry - sp.OS - 1, sp.X - 5, head=None, foot=None)
        return U(b, st, bar, top)
    return U(stem(sp, x0, 0, sp.t_top, head=None), bar)


def g_s(sp, caps=False):
    """The s: a pen stroke (the face's own V and H) along two bowls and a spine, its ends then cut by the face's
    rule round each bowl's centre, like every other terminal."""
    V, H = sp.V, sp.H
    top = sp.X + sp.OS
    bot = -sp.OS
    W = sp.o_w * sp.s_w * (1.12 if caps else 1.0)
    yT, yB = top - H / 2, bot + H / 2
    span = yT - yB
    ry_t, ry_b = span * 0.27, span * 0.29
    yt, yb = yT - ry_t, yB + ry_b
    xl, xr = V / 2 + 6, W - V / 2
    rx_t, rx_b = (W - V) / 2 * 0.94, (W - V) / 2
    cx_t, cx_b = xl + rx_t, xr - rx_b
    k = (yt - yb) * 0.52
    a_hi, a_lo = (sp.s_term or (24, -156))
    # Each arc runs on past its terminal, so the cut has something to cut, but stops short of its bowl's axis: the
    # pen's square end there would bite the spine.
    run = 14 if sp.term == "radial" else 24
    pts = chain(sarc(cx_t, yt, rx_t, ry_t, max(a_hi - run, 4), 180, e=sp.e),
                cubic((xl, yt), (xl, yt - k), (xr, yb + k), (xr, yb)),
                sarc(cx_b, yb, rx_b, ry_b, 0, max(a_lo - run, -176), e=sp.e))
    p = stroke(pts, V, H)
    sb = sp.but(ball=sp.ball * sp.s_ball)
    p = cut_end(sb, p, cx_t, yt, rx_t - V / 2, ry_t - H / 2, a_hi, "ccw", rx=rx_t + V / 2, ry=ry_t + H / 2)
    p = cut_end(sb, p, cx_b, yb, rx_b - V / 2, ry_b - H / 2, a_lo, "ccw", rx=rx_b + V / 2, ry=ry_b + H / 2)
    if sp.serif and sp.term == "vertical":
        # Beaks: short upright serifs along each end's cut, inside the bowl's outer curve.
        r, h, br = sp.serif
        bw, bl = h * 1.25, sp.X * 0.21
        xt_ = cx_t + (rx_t - V / 2) * math.cos(math.radians(a_hi))
        xb_ = cx_b + (rx_b - V / 2) * math.cos(math.radians(a_lo))
        top_o = se(cx_t, yt, rx_t + V / 2, ry_t + H / 2, sp.e)
        bot_o = se(cx_b, yb, rx_b + V / 2, ry_b + H / 2, sp.e)
        p = U(p, I(rect(xt_ - bw, top - bl, xt_, top + 10), top_o), I(rect(xb_, bot - 10, xb_ + bw, bot + bl), bot_o))
    return p


def _isect(p, d, q, e):
    """Where the line through p along d meets the line through q along e."""
    det = d[0] * (-e[1]) - d[1] * (-e[0])
    t = ((q[0] - p[0]) * (-e[1]) - (q[1] - p[1]) * (-e[0])) / det
    return (p[0] + t * d[0], p[1] + t * d[1])


def _slope(t, dx_fixed, dy):
    """A stroke whose two edges pass dx_fixed apart horizontally at the same height... solved for the slope
    (dx per dy) at which its square thickness is t: s = (t*sqrt(1+s^2) + dx_fixed) / dy."""
    s_ = dx_fixed / dy
    for _ in range(30):
        s_ = (t * math.sqrt(1 + s_ * s_) + dx_fixed) / dy
    return s_


def _vee(x0, w, top, bot, t_l, t_r, flat=0.0):
    """A v as one outline: the outer edges meet at the bottom in a point (or a short flat), the inner edges meet
    in the crotch. Returns (path, left stroke's width at the top, right stroke's)."""
    bl = (x0 + w / 2 - flat / 2, bot)
    br = (x0 + w / 2 + flat / 2, bot)
    dl = (bl[0] - x0, bl[1] - top)
    dr = (br[0] - (x0 + w), br[1] - top)
    whl = t_l * math.hypot(*dl) / abs(dl[1])
    whr = t_r * math.hypot(*dr) / abs(dr[1])
    c = _isect((x0 + whl, top), dl, (x0 + w - whr, top), dr)
    pts = [(x0, top), bl] + ([br] if flat else []) + [(x0 + w, top), (x0 + w - whr, top), c, (x0 + whl, top)]
    return poly(pts), whl, whr


def g_v(sp):
    X = sp.X
    flat = sp.V * sp.apex_w
    ov = 0 if flat else sp.apex_ov
    v, whl, whr = _vee(0, sp.v_w, X, -ov, sp.V * sp.diag_t, sp.V * sp.diag_t * sp.diag_thin, flat)
    return U(v, slab_on(sp, 0, whl, X, False), slab_on(sp, sp.v_w - whr, sp.v_w, X, False))


def g_w(sp):
    """w as one outline: four strokes, pointed (or short flats) at the two feet and at the middle apex, which
    reaches the x-height."""
    X = sp.X
    W = sp.v_w * 1.46
    flat = sp.V * sp.apex_w
    ov = 0 if flat else sp.apex_ov
    bot = -ov
    t1 = sp.V * sp.diag_t * 0.92
    t2 = t1 * sp.diag_thin
    B1 = (W * 0.26, bot)
    B2 = (W - W * 0.26, bot)
    M = (W / 2, X)
    f = flat / 2
    # S1: outer edge from the top-left corner to the foot.
    d1 = (B1[0] - f - 0, bot - X)
    wh1 = t1 * math.hypot(*d1) / abs(d1[1])
    # S2: lower-right edge through the foot, upper-left edge through the apex.
    s2 = _slope(t2, (M[0] - f) - (B1[0] + f), X - bot)       # dx per dy, up the stroke
    d2 = (s2, 1.0)
    d3 = (-s2, 1.0)
    d4 = (W - (B2[0] + f), X - bot)
    wh4 = t1 * math.hypot(*d4) / abs(d4[1])
    Mi = _isect((B1[0] + f, bot), d2, (B2[0] - f, bot), d3)
    C1 = _isect((wh1, X), d1, (M[0] - f, X), d2)
    C2 = _isect((W - wh4, X), d4, (M[0] + f, X), d3)
    pts = [(0, X), (B1[0] - f, bot)] + ([(B1[0] + f, bot)] if f else []) + [Mi] + \
          ([(B2[0] - f, bot)] if f else []) + [(B2[0] + f, bot) if f else B2, (W, X), (W - wh4, X), C2] + \
          ([(M[0] + f, X), (M[0] - f, X)] if f else [M]) + [C1, (wh1, X)]
    return U(poly(pts), slab_on(sp, 0, wh1, X, False), slab_on(sp, W - wh4, W, X, False))


def g_y(sp):
    X, t = sp.X, sp.V * sp.diag_t
    w = sp.v_w * 1.02
    x0 = w * 0.50
    whr = wh_for(t * sp.diag_thin, (w, X), (x0, 0))
    tr = (w - whr / 2, X)
    dxdy = (x0 - tr[0]) / (0 - X)
    br = (tr[0] + dxdy * (sp.DESC - X), sp.DESC)
    right = diag(tr, br, whr)
    whl = wh_for(t, (0, X), (x0, 0))
    left = diag((whl / 2, X), (x0 - whr / 2 + whl / 2, 0), whl)
    tail = None
    if sp.serif:
        tail = rect(br[0] - whr / 2 - sp.serif[0] * 1.6, sp.DESC, br[0] + whr / 2, sp.DESC + sp.serif[1])
    return U(right, I(left, above(-1)), tail, slab_on(sp, 0, whl, X, False), slab_on(sp, w - whr, w, X, False))


def g_x(sp):
    X, t = sp.X, sp.V * sp.diag_t
    w = sp.v_w * 0.96
    wa = wh_for(t, (0, X), (w, 0))
    wb = wh_for(t * sp.diag_thin, (w, X), (0, 0))
    a = poly([(0, X), (wa, X), (w, 0), (w - wa, 0)])
    b = poly([(w - wb, X), (w, X), (wb, 0), (0, 0)])
    return U(a, b, slab_on(sp, 0, wa, X, False), slab_on(sp, w - wb, w, X, False),
             slab_on(sp, 0, wb, 0, True), slab_on(sp, w - wa, w, 0, True))


def g_k(sp):
    X, V = sp.X, sp.V
    w = sp.k_w
    st = stem(sp, 0, 0, sp.ASC)
    yj = X * 0.34
    t = V * sp.diag_t * 0.95
    wa = wh_for(t * sp.diag_thin, (w, X), (V, yj))
    arm = poly([(w - wa, X), (w, X), (V + 1, yj), (V - 1, yj), (V - 1, yj + wa * 0.75)])
    p0 = (V + (w - V) * 0.30, yj + (X - yj) * 0.30)
    wl = wh_for(t, p0, (w, 0))
    leg = poly([(p0[0] - wl / 2, p0[1]), (p0[0] + wl / 2, p0[1]), (w, 0), (w - wl, 0)])
    return U(st, arm, leg, slab_on(sp, w - wa, w, X, False), slab_on(sp, w - wl, w, 0, True))


def g_z(sp):
    X = sp.X
    w = sp.v_w * 0.90
    hb = sp.H * 0.95
    top = rect(10, X - hb, w - 6, X)
    bot = rect(0, 0, w, hb)
    t = sp.V * sp.diag_t
    wd = wh_for(t, (w - 6, X - hb), (0, hb))
    d = poly([(w - 6 - wd, X - hb), (w - 6, X - hb), (wd, hb), (0, hb)])
    return U(top, bot, d)


# --- Capitals and punctuation ----------------------------------------------------------------------------------

def caps(sp):
    return sp.but(X=sp.C, V=sp.CV, H=sp.CH)


def c_H(sp):
    c = caps(sp)
    w = sp.C * 0.86
    return U(stem(c, 0, 0, sp.C, head="LR"), stem(c, w - sp.CV, 0, sp.C, head="LR"),
             rect(sp.CV - 1, sp.C * 0.47 - sp.CH * 0.45, w - sp.CV + 1, sp.C * 0.47 + sp.CH * 0.45))


def c_S(sp):
    return g_s(caps(sp), caps=True)


def c_Y(sp):
    c = caps(sp)
    C, t = sp.C, sp.CV * sp.diag_t
    w = sp.C * 0.88
    yj = C * 0.42
    mid = w / 2
    st = stem(c, mid - sp.CV / 2, 0, yj + 2, head=None)
    wl = wh_for(t, (0, C), (mid, yj))
    wr = wh_for(t * sp.diag_thin, (w, C), (mid, yj))
    left = poly([(0, C), (wl, C), (mid + sp.CV / 2, yj), (mid - sp.CV / 2, yj)])
    right = poly([(w - wr, C), (w, C), (mid + sp.CV / 2 * (wr / wl), yj), (mid - sp.CV / 2, yj)])
    return U(st, left, right, slab_on(c, 0, wl, C, False), slab_on(c, w - wr, w, C, False))


def p_period(sp):
    d = sp.V * sp.dot_k
    return dot(sp, d / 2, d / 2, d)


def p_comma(sp):
    d = sp.V * sp.dot_k
    head = dot(sp, d / 2, d / 2, d)
    tail = stroke(cubic((d * 0.78, d * 0.45), (d * 0.80, -30), (d * 0.55, -110), (d * 0.05, -170)), d * 0.62, d * 0.62,
                  taper1=(0.35, 160))
    return U(head, tail)


LOWER = "abcdefghijklmnopqrstuvwxyz"
CAPS = "HSY"


def glyph(sp, n):
    if n in LOWER:
        return globals()["g_" + n](sp)
    if n in CAPS:
        return globals()["c_" + n](sp)
    return {"period": p_period, "comma": p_comma}[n](sp)


def glyphs(sp):
    out = {}
    for c in LOWER + CAPS:
        out[c] = (ord(c), drop_specks(glyph(sp, c)))
    out["period"] = (ord("."), glyph(sp, "period"))
    out["comma"] = (ord(","), glyph(sp, "comma"))
    return out


SPECS = {
    # Built from the circle and the line: every round the same near-circle, monoline (rounds' tops 14% lighter),
    # every terminal cut along a radius, every diagonal meeting in a point. A single-storey a.
    "orbit": Spec("Orbit", V=134, H=116, CV=144, CH=124, o_w=548, n_w=466, diag_t=0.92, v_w=520, k_w=470, sb=50,
                  csb=62),
    # Built on the squircle (Starhop's icon and every card's corners): rounds are superellipses, terminals are
    # level cuts, diagonals end in a short flat, a two-storey a. Precise, like an instrument's dial.
    "vega": Spec("Vega", X=520, ASC=740, DESC=-210, V=130, H=108, CV=140, CH=116, e=2.7, o_w=500, n_w=448,
                 bowl_k=0.99, arch_cy=0.56, kappa=12, into=0.7, a_single=False, a_w=0.96, a_term=142,
                 a_bowl=0.58, term="horizontal", c_open=34, e_open=-30, r_term=52, j_term=-150, f_term=26,
                 t_hook=True, t_term=-24, apex_w=0.62, apex_ov=0, s_term=(30, -150), s_w=0.84, v_w=470,
                 bar_l=62, bar_r=112, sb=56, csb=66),
    # A serif: rounds with a strong vertical stress, bracketed slab serifs, terminals cut upright and finished in a
    # ball (a star's dot, the i's and the period's round too). The plate lettering of a star atlas.
    "atlas": Spec("Atlas", X=476, ASC=740, DESC=-215, V=138, H=48, CV=148, CH=54, e=2.0, o_w=484, n_w=462,
                  bowl_k=0.98, arch_cy=0.46, kappa=58, into=0.62, a_single=False, a_w=0.92, a_term=150,
                  a_bowl=0.56, term="vertical", ball=0.86, s_ball=0, c_open=40, e_open=-34, r_term=40, j_term=-140,
                  f_term=36, t_hook=True, t_term=-40, t_top=600, diag_thin=0.42, serif=(40, 20, 24), s_term=(40, -140),
                  s_w=0.80, v_w=500, k_w=470, bar_l=50, bar_r=104, dot_k=1.12, sb=36, csb=48),
}
