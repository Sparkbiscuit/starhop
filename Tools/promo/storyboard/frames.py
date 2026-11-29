#!/usr/bin/env python3
"""Frames for the v2 storyboards (2026-11-29): the ads sell the product to someone scrolling who has never heard of
Starhop.

    python3 -I Tools/promo/storyboard/frames.py [name ...]   # build/promo/previz/v2/<name>-16x9.png and -9x16.png

Nick on the merged boards: far too abstract; more of the app; the drop has to show what the app is for; clear to a
non-captive audience. So the galaxy stays (previz.py draws it), and pieces of the real interface float in it as
Liquid Glass panels, drawn from the demo store's own screens: a song card with its key and BPM, Try Next, Jot a
Transition with its flames, Saved, Booth's Request and its Path to, Booth's big Now and Up Next, a set's mix chips.
Pieces of the app, never a phone or a screenshot in a frame. Every name is the demo library's
(Tools/storeshots/demo/make_demo.py: fictional songs and artists), and every word on a panel is the app's own
(App/Resources/Localizable.xcstrings).

Two passes a frame: the galaxy renders first, then the panels go over it, each frosted from a blurred copy of what's
behind it. Boards, not renders: Eevee does the real glass after Nick's yes. Captions are board.swift's, so each
layout leaves the caption's place clear: the lower fifth of a 16:9 frame; in a 9:16 frame the band under the apps'
top bar, with the bottom fifth and the right edge left to the apps' own buttons.
"""
import importlib.util
import math
import os
import shutil
import subprocess
import sys
from collections import deque

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import previz as pz  # noqa: E402
from previz import G, P, Cam, scene, hops, add, sub, mul, unit, norm, lerp, cross, r2, GOLD  # noqa: E402

ROOT = pz.ROOT
OUT = os.path.join(ROOT, "build", "promo", "previz", "v2")
FONT = "Helvetica Neue"
UP = (0, 0, 1)
GREEN = "#7FE0A0"
CYAN = "#5FD0F0"


def load_demo():
    spec = importlib.util.spec_from_file_location("make_demo", os.path.join(ROOT, "Tools", "storeshots", "demo", "make_demo.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return {title: (slug, artist, key, bpm) for slug, title, artist, key, bpm, *_ in mod.SONGS}


DEMO = load_demo()


def key_colour(code):
    return (r2.KEY_A if code.endswith("A") else r2.KEY_B)[int(code[:-1])]


def rgb(c):
    return tuple(int(c[k:k + 2], 16) for k in (1, 3, 5))


# --- The cast: the demo library's songs on the galaxy's stars ----------------------------------------------------

def bfs_path(a, b):
    prev, q = {a: None}, deque([a])
    while q:
        c = q.popleft()
        if c == b:
            break
        for n in sorted(pz.neighbours(c), key=lambda k: norm(sub(P(k), P(b)))):
            if n not in prev:
                prev[n] = c
                q.append(n)
    out = [b]
    while prev[out[-1]] is not None:
        out.append(prev[out[-1]])
    return out[::-1]


def depth_from(a):
    depth, q = {a: 0}, deque([a])
    while q:
        c = q.popleft()
        for n in pz.neighbours(c):
            if n not in depth:
                depth[n] = depth[c] + 1
                q.append(n)
    return depth


def outside(p, q):
    """True when a camera square on to p to q, with p on the left, stands outside the disc looking in."""
    d = unit((q[0] - p[0], q[1] - p[1], 0))
    sd = cross(d, UP)
    m = lerp(p, q, 0.5)
    return sd[0] * m[0] + sd[1] * m[1] > 0


_a = pz.A
_d = depth_from(_a)
_far = max((k for k, v in _d.items() if v == 4), key=lambda k: norm(sub(P(k), P(_a))))
PATH = bfs_path(_a, _far)[::-1]          # Find a Path's route, as the demo store draws it: Velvet Static to Tidewater
VELVET, TIDE = PATH[0], PATH[-1]
_near = sorted(pz.neighbours(VELVET) - set(PATH), key=lambda k: norm(sub(P(k), P(VELVET))))
DOVE = next((k for k in _near if outside(P(VELVET), P(k))), _near[0])      # the mix that gets saved
TRY = [k for k in _near if k != DOVE][:2]
if len(TRY) < 2:
    TRY += sorted((k for k in range(len(G.songs)) if k not in PATH + [DOVE] + TRY),
                  key=lambda k: norm(sub(P(k), P(VELVET))))[:2 - len(TRY)]
_s0 = G.nearest_song(5.2, 35)
_sd = depth_from(_s0)
SET = bfs_path(_s0, max((k for k, v in _sd.items() if v == 4), key=lambda k: norm(sub(P(k), P(_s0)))))

NAMES = dict(zip(PATH, ["Velvet Static", "Last Tram Home", "Low Orbit", "Glasshouse", "Tidewater"]))
NAMES[DOVE] = "Dovetail"
NAMES.update(zip(TRY, ["Iron Bloom", "Satellite Hearts"]))
NAMES.update(zip(SET, ["Lemonade Lido", "Sundial", "Paper Lanterns", "Night Ferry", "Ferris Wheel"]))
# The set's mix chips, as the demo store's Friday at Kiln has them: relation, tempo step, flames.
SET_CHIPS = [("Key +1", "≈+0.9%", 4), ("Same key", "≈+5.2%", 4), ("Key +1", "≈+1.6%", 3), ("Key +1", "≈+0.8%", 4)]
CAST = set(NAMES)
OTHERS = [t for t in DEMO if t not in NAMES.values()]
# Every other star gets a name too, for the labels that show the map is a library: the demo song whose key's colour
# is nearest the star's own, so the wheel's wash stays as it is and a label's chip matches its star.
for k in range(len(G.songs)):
    if k not in NAMES:
        c = rgb(G.songs[k][1])
        ranked = sorted(OTHERS, key=lambda t: sum((a - b) ** 2 for a, b in zip(rgb(key_colour(DEMO[t][2])), c)))
        NAMES[k] = ranked[(k * 7) % 3]
# The cast's stars wear their own keys' colours, as the Star Map's Keys view has them.
for k in CAST:
    G.songs[k] = (G.songs[k][0], key_colour(DEMO[NAMES[k]][2]))
HERO = (VELVET, DOVE)


# --- The panels ----------------------------------------------------------------------------------------------------

def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


FLAME = ("M0,-11 C3.5,-7 8,-3.6 7.6,2.4 C7.2,7.8 3.6,11 0,11 C-3.6,11 -7.4,8 -7.6,2.8 C-7.8,-1.2 -5.6,-4 -3.4,-6 "
         "C-3.4,-2.6 -2,-0.2 -0.2,0.8 C1.2,-2.4 1.6,-6.2 0,-11 Z")


def hit(r, rects, pad=0.0):
    return any(not (r[2] + pad < o[0] or r[0] - pad > o[2] or r[3] + pad < o[1] or r[1] - pad > o[3]) for o in rects)


class UI:
    def __init__(self, w, h, cam, bg, pos=None):
        self.w, self.h, self.cam, self.bg = w, h, cam, bg
        self.u = min(w, h) / 540
        self.defs, self.body, self.n = [], [], 0
        self.pos = pos or P
        self.used = []          # rectangles taken, for labels to keep off
        self.tall = h > w

    def gid(self, k):
        self.n += 1
        return f"{k}{self.n}"

    def at(self, i):
        q = self.cam.project(self.pos(i))
        return None if q is None else (q[0], q[1])

    def tw(self, s, size, weight=400):
        return len(s) * size * (0.585 if weight >= 600 else 0.54)

    def text(self, x, y, s, size, weight=400, fill="#FFFFFF", op=1.0, anchor="start", spacing=0.0):
        self.body.append(f'<text x="{x:.1f}" y="{y:.1f}" font-family="{FONT}" font-size="{size:.1f}" '
                         f'font-weight="{weight}" fill="{fill}" fill-opacity="{op:.2f}" text-anchor="{anchor}" '
                         f'letter-spacing="{spacing:.2f}">{esc(s)}</text>')

    def caps(self, x, y, s, size=11.5, op=0.55, fill="#FFFFFF", anchor="start"):
        self.text(x, y, s.upper(), size * self.u, 700, fill, op, anchor, spacing=1.5 * self.u)

    def rect(self, x, y, w, h, r, fill="#FFFFFF", op=0.07, stroke=0.14):
        st = f' stroke="#FFFFFF" stroke-opacity="{stroke}" stroke-width="{0.9 * self.u:.2f}"' if stroke else ""
        self.body.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{r:.1f}" fill="{fill}" '
                         f'fill-opacity="{op}"{st}/>')

    def glow(self, x, y, w, h, r, colour, op=0.8, blur=10):
        g = self.gid("gw")
        self.defs.append(f'<filter id="{g}" x="-60%" y="-120%" width="220%" height="340%"><feGaussianBlur '
                         f'stdDeviation="{blur * self.u:.1f}"/></filter>')
        self.body.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{r:.1f}" fill="{colour}" '
                         f'fill-opacity="{op}" filter="url(#{g})"/>')

    def glass(self, x, y, w, h, r=None, tint=0.42, blur=13, lift=True):
        """Liquid Glass, for a board: what's behind, blurred and darkened, a sheen, a rim brighter at the top."""
        u = self.u
        r = 18 * u if r is None else r
        c, f, s, g, rim = (self.gid(k) for k in ("c", "f", "sh", "gl", "rim"))
        self.defs.append(f'<clipPath id="{c}"><rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{r:.1f}"/></clipPath>')
        self.defs.append(f'<filter id="{f}" filterUnits="userSpaceOnUse" x="{x - 60:.0f}" y="{y - 60:.0f}" '
                         f'width="{w + 120:.0f}" height="{h + 120:.0f}"><feGaussianBlur stdDeviation="{blur * u:.1f}"/></filter>')
        self.defs.append(f'<linearGradient id="{g}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" '
                         f'stop-opacity="0.16"/><stop offset="0.4" stop-color="#FFFFFF" stop-opacity="0.04"/>'
                         f'<stop offset="1" stop-color="#FFFFFF" stop-opacity="0.07"/></linearGradient>')
        self.defs.append(f'<linearGradient id="{rim}" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="#FFFFFF" '
                         f'stop-opacity="0.7"/><stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0.12"/>'
                         f'<stop offset="1" stop-color="#FFFFFF" stop-opacity="0.3"/></linearGradient>')
        if lift:
            self.defs.append(f'<filter id="{s}" x="-40%" y="-40%" width="180%" height="180%"><feGaussianBlur '
                             f'stdDeviation="{12 * u:.1f}"/></filter>')
            self.body.append(f'<rect x="{x:.1f}" y="{y + 8 * u:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{r:.1f}" '
                             f'fill="#000" fill-opacity="0.5" filter="url(#{s})"/>')
        self.body.append(f'<g clip-path="url(#{c})"><image xlink:href="{self.bg}" x="0" y="0" width="{self.w}" '
                         f'height="{self.h}" filter="url(#{f})"/>'
                         f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" fill="#0B1020" fill-opacity="{tint}"/>'
                         f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" fill="url(#{g})"/></g>'
                         f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{r:.1f}" fill="none" '
                         f'stroke="url(#{rim})" stroke-width="{1.1 * u:.2f}"/>')
        self.used.append((x, y, x + w, y + h))

    # Pieces, as the app draws them.
    def chip(self, x, cy, label, colour, size=13):
        """A key chip: the key's colour, tinted behind."""
        u = self.u
        s = size * u
        w, h = self.tw(label, s, 600) + s * 0.9, s * 1.55
        self.body.append(f'<rect x="{x:.1f}" y="{cy - h / 2:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{h * 0.28:.1f}" '
                         f'fill="{colour}" fill-opacity="0.24"/>')
        self.text(x + w / 2, cy + s * 0.36, label, s, 700, r2.mix(colour, "#FFFFFF", 0.35), anchor="middle")
        return w

    def pill(self, x, cy, label, size=12, colour="#FFFFFF", fill_op=0.1):
        """A grey chip, as the mix chips are: Relative, ≈+0.8%, Key +1."""
        u = self.u
        s = size * u
        w, h = self.tw(label, s, 600) + s * 1.1, s * 1.6
        if fill_op:
            self.body.append(f'<rect x="{x:.1f}" y="{cy - h / 2:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{h * 0.3:.1f}" '
                             f'fill="{colour}" fill-opacity="{fill_op}"/>')
        self.text(x + w / 2, cy + s * 0.36, label, s, 600, colour, 0.92, anchor="middle")
        return w

    def flames(self, x, cy, n, of=5, size=16, gap=1.25):
        u = self.u
        s = size * u / 22
        for k in range(of):
            fx = x + k * size * u * gap + size * u / 2
            if k < n:
                g = self.gid("fl")
                self.defs.append(f'<linearGradient id="{g}" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#FF7A1A"/>'
                                 f'<stop offset="1" stop-color="#FFC24A"/></linearGradient>')
                self.body.append(f'<path d="{FLAME}" transform="translate({fx:.1f} {cy:.1f}) scale({s:.3f})" fill="url(#{g})"/>')
            else:
                self.body.append(f'<path d="{FLAME}" transform="translate({fx:.1f} {cy:.1f}) scale({s:.3f})" fill="none" '
                                 f'stroke="#FFFFFF" stroke-opacity="0.35" stroke-width="{1.6 / s * u:.2f}"/>')
        return of * size * u * gap

    def cover(self, x, y, s, name):
        slug = DEMO[name][0]
        c = self.gid("cv")
        self.defs.append(f'<clipPath id="{c}"><rect x="{x:.1f}" y="{y:.1f}" width="{s:.1f}" height="{s:.1f}" rx="{s * 0.16:.1f}"/></clipPath>')
        self.body.append(f'<image xlink:href="covers/{slug}.png" x="{x:.1f}" y="{y:.1f}" width="{s:.1f}" height="{s:.1f}" '
                         f'clip-path="url(#{c})" preserveAspectRatio="xMidYMid slice"/>')

    def clear(self, cx, cy):
        """The ⊗ that clears a Jot field."""
        u = self.u
        self.body.append(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{8 * u:.1f}" fill="#FFFFFF" fill-opacity="0.28"/>')
        for s_ in (1, -1):
            self.body.append(f'<line x1="{cx - 3.2 * u:.1f}" y1="{cy - 3.2 * s_ * u:.1f}" x2="{cx + 3.2 * u:.1f}" '
                             f'y2="{cy + 3.2 * s_ * u:.1f}" stroke="#0B1020" stroke-width="{1.6 * u:.1f}" stroke-linecap="round"/>')

    def caret(self, x, y, h):
        self.body.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{2.2 * self.u:.1f}" height="{h:.1f}" rx="{1.1 * self.u:.1f}" fill="{GOLD}"/>')

    def song_card(self, x, y, name, label=None, w=None, size=1.0):
        """The Star Map's song card: cover, title, artist, the key chip and the BPM."""
        u = self.u * size
        slug, artist, key, bpm = DEMO[name]
        w = w or max(250 * u, (self.tw(name, 23 * u, 700) + 104 * u))
        h = (92 if label is None else 112) * u
        self.glass(x, y, w, h, r=18 * u)
        top = y + 12 * u
        if label:
            self.text(x + 16 * u, y + 24 * u, label, 11.5 * u, 700, GOLD if label == "NOW" else "#FFFFFF",
                      0.95 if label == "NOW" else 0.6, spacing=1.4 * u)
            top += 20 * u
        self.cover(x + 14 * u, top, 66 * u, name)
        tx = x + 94 * u
        self.text(tx, top + 22 * u, name, 22 * u, 700)
        self.text(tx, top + 42 * u, artist, 14.5 * u, 400, op=0.6)
        cw = self.chip(tx, top + 59 * u, key, key_colour(key), 12.5 * size)
        self.text(tx + cw + 8 * u, top + 63.5 * u, f"{bpm} BPM", 13.5 * u, 600, op=0.85)
        return (x, y, w, h)

    def leader(self, a, b, op=0.45):
        self.body.append(f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{b[0]:.1f}" y2="{b[1]:.1f}" stroke="#FFFFFF" '
                         f'stroke-opacity="{op}" stroke-width="{0.9 * self.u:.2f}"/>')

    # Names on stars, as the Star Map writes them; a key chip beside a name when the key is the point.
    def label(self, i, sides=("right", "left", "above", "below"), size=15, chip=True, op=0.92, strict=False, under=None):
        p = self.at(i)
        if p is None:
            return None
        u = self.u
        name = NAMES[i]
        key = DEMO[name][2]
        s = size * u
        tw = self.tw(name, s, 600)
        cw = (self.tw(key, s * 0.78, 600) + s * 0.7 + 6 * u) if chip else 0
        W = tw + cw
        gap = 12 * u
        extra = s * 1.2 if under else 0
        best = fallback = None
        for side in sides:
            if side == "right":
                x0, y = p[0] + gap, p[1] + s * 0.35
            elif side == "left":
                x0, y = p[0] - gap - W, p[1] + s * 0.35
            elif side == "above":
                x0, y = p[0] - W / 2, p[1] - 13 * u - extra
            else:
                x0, y = p[0] - W / 2, p[1] + 13 * u + s * 0.75
            r = (x0 - 3 * u, y - s, x0 + W + 3 * u, y + s * 0.35 + extra)
            inside = r[0] > 0.02 * self.w and r[2] < 0.98 * self.w and r[1] > 0.02 * self.h and r[3] < 0.98 * self.h
            if inside and not hit(r, self.used, 4 * u):
                best = (x0, y, r)
                break
            if inside and fallback is None or fallback is None and side == sides[-1]:
                fallback = (x0, y, r)
        if best is None and (strict or fallback is None):
            return None
        best = best or fallback
        x0, y, r = best
        g = self.gid("lh")
        self.defs.append(f'<filter id="{g}" x="-20%" y="-60%" width="140%" height="220%"><feGaussianBlur stdDeviation="{5 * u:.1f}"/></filter>')
        self.body.append(f'<rect x="{x0 - 4 * u:.1f}" y="{y - s:.1f}" width="{W + 8 * u:.1f}" height="{s * 1.4 + extra:.1f}" '
                         f'rx="{s * 0.5:.1f}" fill="#02040A" fill-opacity="0.55" filter="url(#{g})"/>')
        self.text(x0, y, name, s, 600, op=op)
        if chip:
            self.chip(x0 + tw + 6 * u, y - s * 0.33, key, key_colour(key), size * 0.78)
        if under:
            self.caps(x0, y + s * 1.15, under, 10.5, 0.95, GOLD)
        self.used.append(r)
        self.used.append((p[0] - 7 * u, p[1] - 7 * u, p[0] + 7 * u, p[1] + 7 * u))
        return r

    def free_labels(self, n, avoid=(), box=None, min_gap=110, size=13.5, chip=False):
        """Names on n more stars, spread over box, none on a panel, a caption or each other."""
        box = box or safe(self.w, self.h)
        cands = []
        for i in range(len(G.songs)):
            if i in avoid:
                continue
            q = self.cam.project(self.pos(i))
            if q is None:
                continue
            x, y, z = q
            if box[0] < x < box[2] and box[1] < y < box[3]:
                cands.append((z, i, x, y))
        cands.sort()
        picked, names = [], set(NAMES[k] for k in avoid)
        for z, i, x, y in cands:
            if len(picked) >= n:
                break
            if NAMES[i] in names or any(math.hypot(x - a, y - b) < min_gap * self.u for a, b in picked):
                continue
            if hit((x - 6, y - 6, x + 6, y + 6), self.used, 10 * self.u):
                continue
            if self.label(i, size=size, op=0.8, chip=chip, strict=True):
                picked.append((x, y))
                names.add(NAMES[i])

    def svg(self):
        return (f'<svg {pz.NS} width="{self.w}" height="{self.h}" viewBox="0 0 {self.w} {self.h}"><defs>{"".join(self.defs)}'
                f'</defs><image xlink:href="{self.bg}" x="0" y="0" width="{self.w}" height="{self.h}"/>{"".join(self.body)}</svg>')


# --- Cameras -------------------------------------------------------------------------------------------------------

def fov_for(w, h):
    return 56 if h > w else 40


def pair_view(p, q, w, h, sep=0.42, el=20, x=0.5, y=0.55, fov=None, roll=0.0):
    """A camera square on to p to q with p on the left. sep: their distance apart as a share of the frame's width;
    x, y: where their midpoint sits in the frame."""
    fov = fov or fov_for(w, h)
    focal = (h / 2) / math.tan(math.radians(fov) / 2)
    mid = lerp(p, q, 0.5)
    d = unit((q[0] - p[0], q[1] - p[1], 0))
    sd = unit(cross(d, UP))
    span = norm(sub(q, p))
    dist = span * focal / (sep * w)
    e = math.radians(el)
    pos = add(add(mid, mul(sd, dist * math.cos(e))), mul(UP, dist * math.sin(e)))
    look = sub(mid, mul(d, (x - 0.5) * w * dist / focal))
    return Cam(pos, look, fov=fov, w=w, h=h, roll=roll, shift=y - 0.5, raise_tall=False)


def star_view(p, w, h, dist=2.0, el=18, turn=0.0, x=0.5, y=0.5, fov=None, roll=0.0):
    fov = fov or fov_for(w, h)
    focal = (h / 2) / math.tan(math.radians(fov) / 2)
    o = (p[0], p[1], 0)
    o = unit(o) if norm(o) > 1e-6 else (0, -1, 0)
    c, s = math.cos(turn), math.sin(turn)
    o = (o[0] * c - o[1] * s, o[0] * s + o[1] * c, 0)
    e = math.radians(el)
    pos = add(add(p, mul(o, dist * math.cos(e))), mul(UP, dist * math.sin(e)))
    right = unit(cross(mul(o, -1), UP))
    look = sub(p, mul(right, (x - 0.5) * w * dist / focal))
    return Cam(pos, look, fov=fov, w=w, h=h, roll=roll, shift=y - 0.5, raise_tall=False)


def wide(w, h, top=False):
    if h > w:
        if top:
            return Cam((2.0, -9.5, 15.0), (0, 1.0, -1.2), fov=62, w=w, h=h, roll=0.14, shift=-0.1, raise_tall=False)
        return Cam((0.5, -8.0, 12.0), (0, 1.0, -1.0), fov=64, w=w, h=h, roll=0.08, shift=-0.1, raise_tall=False)
    if top:
        return Cam((3, -15, 19), (0, 0, -1.2), fov=40, w=w, h=h, roll=0.12, shift=-0.04, raise_tall=False)
    return Cam((1.5, -13, 6.2), (0, 0, -1.0), fov=40, w=w, h=h, roll=0.06, shift=-0.06)


def safe(w, h):
    """Where panels and names may go: above a 16:9 caption; in a 9:16 frame under the caption band, above the
    apps' buttons and off their right rail."""
    return (0.04 * w, 0.05 * h, 0.96 * w, 0.76 * h) if w > h else (0.05 * w, 0.28 * h, 0.86 * w, 0.79 * h)


# --- The shots -------------------------------------------------------------------------------------------------------

def shot_hook(w, h):
    tall = h > w
    cam = star_view(P(VELVET), w, h, dist=1.7 if not tall else 2.2, el=14 if not tall else 36, turn=0.45, x=0.68 if not tall else 0.5, y=0.44 if not tall else 0.66)
    bg = dict(routes=0.16, stars_lit=[VELVET], big=[VELVET])

    def ui(u):
        U = u.u
        p = u.at(VELVET)
        if tall:
            r = u.song_card(w / 2 - 165 * U, 0.33 * h, "Velvet Static", label="NOW", w=330 * U, size=1.1)
            u.leader((r[0] + r[2] / 2, r[1] + r[3]), p, 0.3)
        else:
            r = u.song_card(p[0] - 420 * U, p[1] - 68 * U, "Velvet Static", label="NOW", w=330 * U, size=1.1)
            u.leader((r[0] + r[2], r[1] + r[3] / 2), p, 0.3)
    return cam, bg, ui


def trynext_panel(u, x, y, w):
    """Try Next, as a song's page has it: what follows well, each with how well, the best with its reasons."""
    U = u.u
    rows = [(DOVE, "Should work", "127 to 128 BPM (+0.8%), 12A to 12B, same energy"),
            (TRY[0], "Should work", None), (TRY[1], "Worth a try", None)]
    h = (46 + 72 + 2 * 54 + 8) * U
    u.glass(x, y, w, h, r=22 * U, tint=0.5)
    u.caps(x + 18 * U, y + 28 * U, "Try Next")
    u.text(x + w - 18 * U, y + 28 * U, "after Velvet Static", 12 * U, 400, op=0.5, anchor="end")
    ry = y + 40 * U
    for k, (i, band, why) in enumerate(rows):
        name = NAMES[i]
        _, artist, key, bpm = DEMO[name]
        if k:
            u.body.append(f'<line x1="{x + 68 * U:.1f}" y1="{ry:.1f}" x2="{x + w - 16 * U:.1f}" y2="{ry:.1f}" '
                          f'stroke="#FFFFFF" stroke-opacity="0.1"/>')
        rh = 54 * U if not why else 72 * U
        u.cover(x + 16 * U, ry + 7 * U, 40 * U, name)
        u.text(x + 68 * U, ry + 25 * U, name, 16.5 * U, 700)
        cw = u.chip(x + 68 * U, ry + 41 * U, key, key_colour(key), 11)
        u.text(x + 68 * U + cw + 7 * U, ry + 45 * U, str(bpm), 12 * U, 600, op=0.8)
        u.text(x + w - 18 * U, ry + 25 * U, band, 12.5 * U, 700, GREEN if band == "Should work" else "#F6C35B", anchor="end")
        if why:
            u.text(x + 68 * U, ry + 63 * U, why, 11.5 * U, 400, op=0.72)
        ry += rh
    return (x, y, w, h)


def shot_trynext(w, h):
    tall = h > w
    cam = star_view(P(VELVET), w, h, dist=2.7 if not tall else 4.0, el=32 if not tall else 46, turn=0.4, x=0.68 if not tall else 0.5,
                    y=0.4 if not tall else 0.66)
    cands = [DOVE] + TRY
    bg = dict(routes=0.12, dashed=[(VELVET, c) for c in cands], stars_lit=[VELVET] + cands, big=[VELVET])

    def ui(u):
        U = u.u
        if tall:
            trynext_panel(u, 0.06 * w, 0.29 * h, 0.8 * w)
        else:
            trynext_panel(u, 0.045 * w, 0.07 * h, 370 * U)
        u.label(VELVET, size=15, sides=("below", "left", "right"))
        for i in cands:
            u.label(i, size=13.5, chip=False)
    return cam, bg, ui


def shot_pick(w, h, along=False):
    tall = h > w
    if along:
        cam = pair_view(P(VELVET), P(DOVE), w, h, sep=0.6 if not tall else 0.66, el=7, y=0.64 if not tall else 0.7,
                        x=0.47, roll=-0.06)
    else:
        cam = pair_view(P(VELVET), P(DOVE), w, h, sep=0.5 if not tall else 0.56, el=22, y=0.62 if not tall else 0.7)
    bg = dict(routes=0.14, dashed=[HERO], stars_lit=list(HERO), big=list(HERO))

    def ui(u):
        U = u.u
        a, b = u.at(VELVET), u.at(DOVE)
        cw = 250 * U if not tall else 236 * U
        size = 1.0 if not tall else 0.92
        top = min(a[1], b[1]) - (150 if not tall else 130) * U
        if tall:
            ra = u.song_card(w * 0.05, top - 120 * U, "Velvet Static", label="NOW", w=cw, size=size)
            rb = u.song_card(w * 0.86 - cw, top, "Dovetail", label="NEXT", w=cw, size=size)
        else:
            ra = u.song_card(a[0] - cw / 2, top, "Velvet Static", label="NOW", w=cw)
            rb = u.song_card(b[0] - cw / 2, top, "Dovetail", label="NEXT", w=cw)
        u.leader((ra[0] + ra[2] / 2, ra[1] + ra[3]), a, 0.3)
        u.leader((rb[0] + rb[2] / 2, rb[1] + rb[3]), b, 0.3)
        if along:
            # The blend under way: the line filling from Now towards Next.
            e = (a[0] + (b[0] - a[0]) * 0.58, a[1] + (b[1] - a[1]) * 0.58)
            g = u.gid("bl")
            u.defs.append(f'<filter id="{g}" x="-20%" y="-200%" width="140%" height="500%"><feGaussianBlur '
                          f'stdDeviation="{5 * U:.1f}"/></filter>')
            u.body.append(f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{e[0]:.1f}" y2="{e[1]:.1f}" stroke="{CYAN}" '
                          f'stroke-width="{7 * U:.1f}" stroke-opacity="0.7" filter="url(#{g})"/>'
                          f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{e[0]:.1f}" y2="{e[1]:.1f}" stroke="#E8FBFF" '
                          f'stroke-width="{2.2 * U:.1f}" stroke-linecap="round"/>'
                          f'<circle cx="{e[0]:.1f}" cy="{e[1]:.1f}" r="{4.5 * U:.1f}" fill="#FFFFFF"/>')
        # The mix check on the line, in Booth's words.
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        t = "127 to 128 BPM · 12A to 12B"
        tw = u.tw(t, 13 * U, 600) + 26 * U
        u.glass(m[0] - tw / 2, m[1] + 16 * U, tw, 30 * U, r=15 * U, lift=False)
        u.text(m[0], m[1] + 36 * U, t, 13 * U, 600, anchor="middle", op=0.92)
    return cam, bg, ui


JOT_H = {"typing": 206, "picked": 262, "flames3": 262, "flames5": 318}


def jot_panel(u, x, y, w, state):
    """Jot a Transition, as the sheet draws it."""
    U = u.u
    h = JOT_H[state] * U
    u.glass(x, y, w, h, r=24 * U, tint=0.52)
    cx, cy = x + 30 * U, y + 30 * U
    u.body.append(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{16 * U:.1f}" fill="#FFFFFF" fill-opacity="0.1"/>')
    for s_ in (1, -1):
        u.body.append(f'<line x1="{cx - 6 * U:.1f}" y1="{cy - 6 * s_ * U:.1f}" x2="{cx + 6 * U:.1f}" y2="{cy + 6 * s_ * U:.1f}" '
                      f'stroke="{GOLD}" stroke-width="{1.9 * U:.1f}" stroke-linecap="round"/>')
    u.text(x + w / 2, y + 35 * U, "Jot a Transition", 16 * U, 700, anchor="middle")
    ready = state != "typing"
    sw, sx, sy = 66 * U, x + w - 80 * U, y + 14 * U
    if state == "flames5":
        u.glow(sx, sy, sw, 32 * U, 16 * U, GOLD, 0.9, 9)
    u.body.append(f'<rect x="{sx:.1f}" y="{sy:.1f}" width="{sw:.1f}" height="{32 * U:.1f}" rx="{16 * U:.1f}" '
                  f'fill="{GOLD}" fill-opacity="{0.95 if state == "flames5" else (0.22 if ready else 0.08)}"/>')
    u.text(sx + sw / 2, sy + 21.5 * U, "Save", 15 * U, 700, "#1A1206" if state == "flames5" else GOLD,
           1 if ready else 0.4, anchor="middle")
    fy = y + 60 * U
    rows = [("From", "Velvet Static"), ("Into", "Dovetail")]
    for k, (lab, name) in enumerate(rows):
        ry = fy + k * 84 * U
        u.rect(x + 14 * U, ry, w - 28 * U, 58 * U, 13 * U)
        u.text(x + 28 * U, ry + 34 * U, lab, 14 * U, 400, op=0.6)
        if state == "typing" and k == 0:
            typed = "Velvet Static > Dove"
            u.text(x + 78 * U, ry + 36 * U, typed, 19 * U, 600)
            u.caret(x + 80 * U + u.tw(typed, 19 * U, 600), ry + 16 * U, 26 * U)
            continue
        if state == "typing":
            u.text(x + 78 * U, ry + 36 * U, "Song or artist", 17 * U, 400, op=0.35)
            continue
        u.cover(x + 74 * U, ry + 8 * U, 42 * U, name)
        u.text(x + 126 * U, ry + 27 * U, name, 18 * U, 700)
        u.text(x + 126 * U, ry + 45 * U, DEMO[name][1], 13 * U, 400, op=0.6)
        key = DEMO[name][2]
        u.chip(x + w - 92 * U, ry + 29 * U, key, key_colour(key), 12)
        u.clear(x + w - 32 * U, ry + 29 * U)
    if state == "typing":
        return (x, y, w, h)
    # Between From and Into: the line that joins them, Relative, the tempo step.
    lx = x + 95 * U
    u.body.append(f'<line x1="{lx:.1f}" y1="{fy + 58 * U:.1f}" x2="{lx:.1f}" y2="{fy + 84 * U:.1f}" stroke="{CYAN}" '
                  f'stroke-width="{2 * U:.1f}"/>')
    pw = u.pill(lx + 12 * U, fy + 71 * U, "Relative", 11, GREEN, 0.16)
    u.pill(lx + 18 * U + pw, fy + 71 * U, "≈+0.8%", 11)
    n = {"picked": 0, "flames3": 3, "flames5": 5}[state]
    u.flames(x + 18 * U, fy + 172 * U, n, size=24, gap=1.45)
    if state == "flames5":
        u.rect(x + 14 * U, fy + 200 * U, w - 28 * U, 44 * U, 12 * U)
        u.text(x + 28 * U, fy + 228 * U, "Swap the hats first, then the bass on the drop", 14 * U, 400, op=0.92)
    return (x, y, w, h)


def shot_jot(w, h, state):
    tall = h > w
    if tall:
        cam = pair_view(P(VELVET), P(DOVE), w, h, sep=0.52, el=42, y=0.73, x=0.47)
    else:
        cam = pair_view(P(VELVET), P(DOVE), w, h, sep=0.34, el=22, y=0.5, x=0.74)
    bg = dict(routes=0.12, dashed=[HERO], stars_lit=list(HERO), big=list(HERO))

    def ui(u):
        U = u.u
        if tall:
            jot_panel(u, 0.06 * w, 0.29 * h, 0.82 * w, state)
        else:
            jot_panel(u, 0.045 * w, 0.07 * h, 400 * U, state)
        u.label(VELVET, sides=("below", "left"), size=15)
        u.label(DOVE, sides=("below", "right"), size=15)
    return cam, bg, ui


def saved_card(u, cx, y, w):
    U = u.u
    h = 166 * U
    x = cx - w / 2
    u.glow(x + 20 * U, y + 20 * U, w - 40 * U, h - 40 * U, 22 * U, GOLD, 0.22, 26)
    u.glass(x, y, w, h, r=26 * U, tint=0.5)
    u.cover(x + 18 * U, y + 18 * U, 48 * U, "Velvet Static")
    u.cover(x + w - 66 * U, y + 18 * U, 48 * U, "Dovetail")
    u.text(x + 76 * U, y + 40 * U, "Velvet Static", 17 * U, 700)
    u.text(x + 76 * U, y + 58 * U, "12A · 127", 12.5 * U, 600, op=0.6)
    u.text(x + w - 76 * U, y + 40 * U, "Dovetail", 17 * U, 700, anchor="end")
    u.text(x + w - 76 * U, y + 58 * U, "12B · 128", 12.5 * U, 600, op=0.6, anchor="end")
    u.text(cx, y + 47 * U, "→", 20 * U, 700, GOLD, anchor="middle")
    fw = 5 * 24 * U * 1.4
    u.flames(cx - fw / 2, y + 100 * U, 5, size=24, gap=1.4)
    # Saved, with its checkmark: the Save button's word once it's done.
    sy = y + 145 * U
    tw = u.tw("Saved", 21 * U, 700)
    x0 = cx - (tw + 26 * U) / 2
    u.body.append(f'<path d="M{x0:.1f},{sy - 7 * U:.1f} l{6 * U:.1f},{6 * U:.1f} l{11 * U:.1f},{-13 * U:.1f}" '
                  f'fill="none" stroke="{GOLD}" stroke-width="{2.8 * U:.1f}" stroke-linecap="round" stroke-linejoin="round"/>')
    u.text(x0 + 26 * U, sy + 1 * U, "Saved", 21 * U, 700, GOLD)
    return (x, y, w, h)


def shot_saved(w, h):
    tall = h > w
    cam = pair_view(P(VELVET), P(DOVE), w, h, sep=0.4 if not tall else 0.56, el=20 if not tall else 40,
                    y=0.62 if not tall else 0.7)
    bg = dict(routes=0.16, gold_hops=[HERO], stars_lit=list(HERO), big=list(HERO), gold_stars=[DOVE])

    def ui(u):
        U = u.u
        saved_card(u, w / 2 if not tall else 0.46 * w, 0.08 * h if not tall else 0.3 * h, 440 * U if not tall else 0.8 * w)
        u.label(VELVET, sides=("left", "below"), size=15)
        u.label(DOVE, sides=("right", "below"), size=15)
    return cam, bg, ui


def shot_line(w, h):
    tall = h > w
    cam = pair_view(P(VELVET), P(DOVE), w, h, sep=0.11 if not tall else 0.17, el=32 if not tall else 50,
                    y=0.42 if not tall else 0.55)
    bg = dict(routes=0.3, gold_hops=[HERO], stars_lit=list(HERO))

    def ui(u):
        u.label(DOVE, sides=("right", "below", "above"), size=14, chip=False)
        u.free_labels(5 if not tall else 4, avoid=set(HERO), min_gap=140)
    return cam, bg, ui


def shot_map(w, h, top=False):
    tall = h > w
    cam = wide(w, h, top)
    bg = dict(routes=0.42, gold_hops=[HERO], stars_lit=list(HERO))

    def ui(u):
        u.label(DOVE, sides=("right", "below"), size=13.5, chip=False)
        u.free_labels(9 if not tall else 7, avoid={DOVE, VELVET}, min_gap=130, size=12.5)
    return cam, bg, ui


def request_field(u, x, y, w, typed, caret=True):
    """Booth's Request: the song you're asked for."""
    U = u.u
    h = 54 * U
    u.glass(x, y, w, h, r=27 * U, tint=0.52)
    ic = (x + 28 * U, y + 26 * U)
    u.body.append(f'<circle cx="{ic[0]:.1f}" cy="{ic[1]:.1f}" r="{7.5 * U:.1f}" fill="none" stroke="{GOLD}" '
                  f'stroke-width="{2.1 * U:.1f}"/><line x1="{ic[0] + 5.5 * U:.1f}" y1="{ic[1] + 5.5 * U:.1f}" '
                  f'x2="{ic[0] + 11 * U:.1f}" y2="{ic[1] + 11 * U:.1f}" stroke="{GOLD}" stroke-width="{2.1 * U:.1f}" '
                  f'stroke-linecap="round"/>')
    u.text(x + 52 * U, y + 34 * U, "Request", 14 * U, 600, op=0.55)
    tx = x + 126 * U
    u.text(tx, y + 35 * U, typed, 20 * U, 700)
    if caret:
        u.caret(tx + u.tw(typed, 20 * U, 700) + 2 * U, y + 15 * U, 25 * U)
    return (x, y, w, h)


def shot_request(w, h, lit=False):
    tall = h > w
    cam = pair_view(P(VELVET), P(TIDE), w, h, sep=0.6 if not tall else 0.56, el=50 if not tall else 58,
                    y=0.5 if not tall else 0.6, x=0.5 if not tall else 0.52)
    bg = dict(routes=0.2, ring=[TIDE], big=[TIDE, VELVET], gold_stars=[VELVET],
              gold_hops=hops(PATH) if lit else [], stars_lit=PATH if lit else [TIDE])

    def ui(u):
        U = u.u
        fw = 340 * U
        request_field(u, (w - fw) / 2 if not tall else 0.06 * w, 0.06 * h if not tall else 0.29 * h, fw, "Tidewater",
                      caret=not lit)
        u.label(VELVET, sides=("left", "below", "above"), size=15, under="Now")
        if lit:
            # The route, and Booth's word for it: Path to Tidewater, 4 hops.
            u.label(TIDE, sides=("below", "right", "left"), size=15)
            for i in PATH[1:-1]:
                u.label(i, sides=("below", "above", "right", "left"), size=14)
            p = u.at(TIDE)
            t = "Path to Tidewater, 4 hops"
            tw = u.tw(t, 13.5 * U, 600) + 28 * U
            bx = min(max(p[0] - tw / 2, 0.04 * w), 0.96 * w - tw - (0.1 * w if tall else 0))
            by = p[1] - 64 * U
            if hit((bx, by, bx + tw, by + 32 * U), u.used, 4 * U):
                by = p[1] + 44 * U
            u.glass(bx, by, tw, 32 * U, r=16 * U, lift=False)
            u.text(bx + tw / 2, by + 21 * U, t, 13.5 * U, 600, GOLD, anchor="middle")
        else:
            u.label(TIDE, sides=("right", "below", "left"), size=15)
    return cam, bg, ui


def booth_panel(u, x, y, w, now, nxt, cue, how, flames, note, hops_left, pressed=False):
    """Booth: Now big, Up Next under it with the cue points, how, the flames and your note; Mixed In."""
    U = u.u
    h = 372 * U
    u.glass(x, y, w, h, r=28 * U, tint=0.56)
    u.text(x + 22 * U, y + 30 * U, f"Path to Tidewater, {hops_left} hops", 12.5 * U, 600, GOLD, 0.95)
    u.caps(x + 22 * U, y + 56 * U, "Now")
    u.text(x + 22 * U, y + 96 * U, now, 38 * U, 700)
    _, artist, k, bpm = DEMO[now]
    u.text(x + 22 * U, y + 118 * U, artist, 15 * U, 400, op=0.62)
    cw = u.chip(x + 22 * U, y + 141 * U, k, key_colour(k), 14)
    u.text(x + 22 * U + cw + 10 * U, y + 146.5 * U, str(bpm), 16 * U, 600, op=0.85)
    u.text(x + w - 22 * U, y + 146.5 * U, "≈ 4:12 / 6:05", 14 * U, 600, op=0.6, anchor="end")
    cy = y + 164 * U
    u.rect(x + 14 * U, cy, w - 28 * U, 128 * U, 16 * U)
    u.caps(x + 30 * U, cy + 26 * U, "Up Next", 11)
    _, _, k2, bpm2 = DEMO[nxt]
    u.text(x + w - 30 * U, cy + 26 * U, str(bpm2), 13.5 * U, 600, op=0.85, anchor="end")
    u.chip(x + w - 82 * U - u.tw(k2, 10.5 * U, 600), cy + 21.5 * U, k2, key_colour(k2), 12)
    u.text(x + 30 * U, cy + 60 * U, nxt, 27 * U, 700)
    u.text(x + 30 * U, cy + 84 * U, cue, 15 * U, 600, op=0.9)
    hx = x + 30 * U
    u.text(hx, cy + 108 * U, how, 13.5 * U, 400, op=0.7)
    u.flames(hx + u.tw(how, 13.5 * U) + 10 * U, cy + 103 * U, flames, of=flames, size=13, gap=1.2)
    u.text(x + 22 * U, y + 312 * U, f"“{note}”", 13 * U, 400, op=0.75)
    by = y + h - 50 * U
    if pressed:
        u.glow(x + 14 * U, by, w - 28 * U, 40 * U, 20 * U, GOLD, 0.9, 11)
    u.body.append(f'<rect x="{x + 14 * U:.1f}" y="{by:.1f}" width="{w - 28 * U:.1f}" height="{40 * U:.1f}" rx="{20 * U:.1f}" '
                  f'fill="{GOLD}"/>')
    u.text(x + w / 2, by + 26.5 * U, "Mixed In", 17 * U, 700, "#1A1206", anchor="middle")
    return (x, y, w, h)


BOOTH = [
    dict(now="Last Tram Home", nxt="Low Orbit", cue="Out 4:48  →  In 0:16", how="Blend · 16 bars", flames=3,
         note="Low cut on Low Orbit as the vocal comes in.", hops_left=3),
    dict(now="Low Orbit", nxt="Glasshouse", cue="Out 5:12  →  In 0:32", how="Echo Out · 8 bars", flames=4,
         note="Let the echo ring, then the kick.", hops_left=2),
]


def shot_booth(w, h, pressed=False):
    tall = h > w
    a, b = (PATH[1], PATH[2]) if not pressed else (PATH[2], PATH[3])
    if tall:
        cam = pair_view(P(a), P(b), w, h, sep=0.42, el=46, x=0.46, y=0.76)
    else:
        cam = pair_view(P(a), P(b), w, h, sep=0.3, el=26, x=0.74, y=0.46)
    played = hops(PATH)[:1 if not pressed else 2]
    bg = dict(routes=0.16, lit=[(a, b)], gold_stars=[a], stars_lit=[b] + PATH, big=[a, b], gold_hops=played)

    def ui(u):
        U = u.u
        if tall:
            booth_panel(u, 0.06 * w, 0.28 * h, 0.8 * w, pressed=pressed, **BOOTH[1 if pressed else 0])
        else:
            booth_panel(u, 0.045 * w, 0.06 * h, 380 * U, pressed=pressed, **BOOTH[1 if pressed else 0])
        u.label(a, sides=("below", "left", "right"), size=14, chip=not tall)
        u.label(b, sides=("below", "right", "above"), size=14, chip=not tall)
    return cam, bg, ui


def set_pos():
    rise = {s: 1.4 + 0.12 * k for k, s in enumerate(SET)}
    return rise, (lambda i: add(P(i), (0, 0, rise.get(i, 0))))


def shot_set(w, h, check=False):
    tall = h > w
    rise, pos = set_pos()
    a, b = pos(SET[0]), pos(SET[-1])
    cam = pair_view(a, b, w, h, sep=0.8 if not tall else 0.7, el=14 if not tall else 22, y=0.46 if not tall else 0.6,
                    x=0.5 if not tall else 0.46)
    bg = dict(routes=0.14, lit=[] if check else hops(SET), gold_hops=hops(SET) if check else [], stars_lit=SET, lift=rise)

    def ui(u):
        U = u.u
        u.pos = pos
        hx, hy = (0.045 * w, 0.06 * h) if not tall else (0.06 * w, 0.29 * h)
        u.glass(hx, hy, 250 * U, 64 * U, r=18 * U)
        u.text(hx + 18 * U, hy + 29 * U, "Friday at Kiln", 19 * U, 700)
        u.text(hx + 18 * U, hy + 50 * U, "5 songs, 31 min", 13 * U, 400, op=0.6)
        if check:
            for k, (i, j) in enumerate(hops(SET)):
                pa, pb = u.at(i), u.at(j)
                rel, step, fl = SET_CHIPS[k]
                m = ((pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2)
                fs = 11
                cw = u.tw(rel, fs * U, 600) + u.tw(step, fs * U, 600) + fl * fs * U * 1.15 + 40 * U
                y0 = max(pa[1], pb[1]) + 34 * U
                x0 = m[0] - cw / 2
                u.glass(x0, y0 - 13 * U, cw, 26 * U, r=13 * U, lift=False)
                p1 = u.pill(x0 + 6 * U, y0, rel, fs, "#FFFFFF", 0.0)
                p2 = u.pill(x0 + 6 * U + p1, y0, step, fs, "#FFFFFF", 0.0)
                u.flames(x0 + 8 * U + p1 + p2, y0, fl, of=fl, size=fs * 1.05, gap=1.1)
        for k, i in enumerate(SET):
            u.label(i, sides=("above", "left", "right", "below"), size=13.5, chip=True)
    return cam, bg, ui


def shot_orbit(w, h):
    tall = h > w
    cam = Cam((16, -14, 7.5) if not tall else (20, -18, 10), (0, 0, -0.5), fov=58 if tall else 40, w=w, h=h, roll=0.1,
              shift=-0.06 if not tall else 0.04)
    return cam, dict(routes=0.38, gold_hops=hops(PATH) + [HERO], stars_lit=PATH + [DOVE]), None


def shot_top(w, h):
    return wide(w, h, top=True), dict(routes=0.3, gold_hops=hops(PATH) + [HERO], stars_lit=PATH + [DOVE]), None


SHOTS = {
    "hook": shot_hook,
    "trynext": shot_trynext,
    "pick": shot_pick,
    "mix": lambda w, h: shot_pick(w, h, along=True),
    "jot-type": lambda w, h: shot_jot(w, h, "typing"),
    "jot-picked": lambda w, h: shot_jot(w, h, "picked"),
    "jot-flames": lambda w, h: shot_jot(w, h, "flames3"),
    "jot-save": lambda w, h: shot_jot(w, h, "flames5"),
    "saved": shot_saved,
    "line": shot_line,
    "map": shot_map,
    "map-top": lambda w, h: shot_map(w, h, top=True),
    "request": shot_request,
    "route": lambda w, h: shot_request(w, h, lit=True),
    "booth": shot_booth,
    "mixed": lambda w, h: shot_booth(w, h, pressed=True),
    "set": shot_set,
    "set-check": lambda w, h: shot_set(w, h, check=True),
    "orbit": shot_orbit,
    "top": shot_top,
}
DIMS = {"wordmark": ("top", 0.5), "endcard": ("top", 0.78)}
TALL = {"jot-flames", "jot-save", "saved", "line", "map", "trynext", "request", "route", "booth", "mixed", "top",
        "wordmark", "endcard"}


def covers():
    os.makedirs(os.path.join(OUT, "covers"), exist_ok=True)
    src = os.path.join(ROOT, "Tools", "storeshots", "demo", "covers")
    for name in set(NAMES.values()):
        slug = DEMO[name][0]
        dst = os.path.join(OUT, "covers", f"{slug}.png")
        if not os.path.exists(dst):
            subprocess.run(["sips", "-Z", "180", os.path.join(src, f"{slug}.png"), "--out", dst], check=True,
                           capture_output=True)


def render(name, w, h, tag):
    base, dim = DIMS.get(name, (name, 0.0))
    cam, bg, ui = SHOTS[base](w, h)
    os.makedirs(os.path.join(OUT, "bg"), exist_ok=True)
    src = os.path.join(OUT, "bg", f"{name}-{tag}.svg")
    with open(src, "w") as f:
        f.write(scene(cam, **bg).svg(dim=dim))
    bgpng = src[:-4] + ".png"
    subprocess.run(["rsvg-convert", "-z", "2", "-o", bgpng, src], check=True)
    out = os.path.join(OUT, f"{name}-{tag}.png")
    if ui is None or dim:
        shutil.copy(bgpng, out)
        return out
    u = UI(w, h, cam, f"bg/{name}-{tag}.png")
    ui(u)
    src2 = os.path.join(OUT, f"{name}-{tag}.svg")
    with open(src2, "w") as f:
        f.write(u.svg())
    subprocess.run(["rsvg-convert", "-z", "2", "-o", out, src2], check=True)
    return out


def main(args):
    os.makedirs(OUT, exist_ok=True)
    covers()
    print("path", [NAMES[k] for k in PATH], "saved", NAMES[VELVET], ">", NAMES[DOVE], "try", [NAMES[k] for k in TRY],
          "set", [NAMES[k] for k in SET], "hero outside", outside(P(VELVET), P(DOVE)))
    for name in args or list(SHOTS) + list(DIMS):
        for tag, (w, h) in (("16x9", (960, 540)), ("9x16", (540, 960))):
            if tag == "9x16" and name not in TALL:
                continue
            print("wrote", os.path.relpath(render(name, w, h, tag), ROOT))


if __name__ == "__main__":
    main(sys.argv[1:])
