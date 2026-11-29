"""Sidebearings and kerning for Starhop Display."""
import glyphs as GL

SPACE = 220

# (left, right) sidebearings by the shape each side shows: straight, round, open or diagonal.
LOWER_SB = {
    "a": (30, 44), "b": (50, 30), "c": (30, 18), "d": (30, 48), "e": (30, 26), "f": (20, -6), "g": (30, 48),
    "h": (50, 46), "i": (50, 48), "j": (-20, 48), "k": (50, 6), "l": (50, 48), "m": (50, 46), "n": (50, 46),
    "o": (30, 30), "p": (50, 30), "q": (30, 48), "r": (50, 4), "s": (26, 26), "t": (10, 6), "u": (46, 50),
    "v": (6, 6), "w": (6, 6), "x": (8, 8), "y": (6, 6), "z": (22, 22),
}


UPPER_SB = {
    "A": (6, 6), "B": (62, 34), "C": (36, 24), "D": (62, 36), "E": (62, 24), "F": (62, 18), "G": (36, 50),
    "H": (62, 62), "I": (62, 62), "J": (12, 62), "K": (62, 8), "L": (62, 10), "M": (56, 56), "N": (58, 58),
    "O": (36, 36), "P": (62, 28), "Q": (36, 36), "R": (62, 12), "S": (30, 30), "T": (10, 10), "U": (58, 58),
    "V": (6, 6), "W": (6, 6), "X": (8, 8), "Y": (6, 6), "Z": (24, 24),
}
FIG_SB = {"zero": (38, 38), "one": (30, 50), "two": (32, 30), "three": (30, 32), "four": (18, 30), "five": (34, 32),
          "six": (38, 34), "seven": (30, 20), "eight": (34, 34), "nine": (34, 38)}
PUNCT_SB = {"period": (42, 42), "comma": (42, 42), "colon": (46, 46), "semicolon": (46, 46), "hyphen": (34, 34),
            "endash": (20, 20), "emdash": (20, 20), "exclam": (50, 50), "question": (30, 30),
            "quotesingle": (44, 44), "quotedbl": (44, 44), "quoteright": (44, 40), "quoteleft": (40, 44),
            "quotedblright": (44, 40), "quotedblleft": (40, 44), "parenleft": (54, 10), "parenright": (10, 54),
            "slash": (0, 0), "ampersand": (30, 16)}


def _edges(path):
    from fontTools.pens.recordingPen import RecordingPen
    rec = RecordingPen()
    path.draw(rec)
    edges, cur, start = [], None, None
    for op, args in rec.value:
        if op == "moveTo":
            cur = start = args[0]
        elif op in ("lineTo", "curveTo", "qCurveTo"):
            p = args[-1]
            edges.append((cur, p))
            cur = p
        elif op in ("closePath", "endPath"):
            if cur != start:
                edges.append((cur, start))
    return edges


def profile(path, y0, y1, step=5.0):
    """Leftmost and rightmost ink at each height from y0 to y1: [(y, left or None, right or None)]."""
    edges = _edges(path)
    out = []
    y = y0 + step / 2
    while y < y1:
        xs = []
        for (ax, ay), (bx, by) in edges:
            if (ay > y) != (by > y):
                xs.append(ax + (y - ay) * (bx - ax) / (by - ay))
        out.append((y, min(xs) if xs else None, max(xs) if xs else None))
        y += step
    return out


# Area spacing: each side's white, out to a depth limit, measured over the zone (x-height or cap height), set to
# match the reference's. Rounds and diagonals come out closer than straights by their own shapes.
REF = {"lower": ("n", 43), "upper": ("H", 56), "fig": ("zero", 34)}   # display spacing: set for 60pt and up
WEDGE_TIGHTEN = 4   # the wedges fill some of the white between stems
DEPTH = {"lower": 72, "upper": 88, "fig": 80}


def _kind(n):
    if len(n) == 1 and n.islower():
        return "lower"
    if len(n) == 1 and n.isupper():
        return "upper"
    if n in ("zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"):
        return "fig"
    return None


def _inside(path, kind):
    top = GL.X if kind == "lower" else GL.C
    D = DEPTH[kind]
    b = path.bounds
    prof = profile(path, 0, top)
    li = ri = 0.0
    for y, l, r in prof:
        li += min((l - b[0]) if l is not None else D, D)
        ri += min((b[2] - r) if r is not None else D, D)
    h = len(prof)
    return li / h, ri / h


def space(drawn, st):
    targets = {}
    for kind, (ref, sb) in REF.items():
        li, ri = _inside(drawn[ref][1], kind)
        # The reference's straight side (n's and H's left; the zero's sides alike) sets both sides' white.
        t = sb + (li if kind != "fig" else (li + ri) / 2) - (WEDGE_TIGHTEN if st.wedge else 0)
        targets[kind] = (t, t)
    out = {}
    for n, (u, path) in drawn.items():
        b = path.bounds
        if b is None:
            out[n] = (SPACE, 0, path)
            continue
        kind = _kind(n)
        if kind:
            li, ri = _inside(path, kind)
            tl, tr = targets[kind]
            lsb, rsb = tl - li, tr - ri
            lsb, rsb = lsb + ADJUST.get(n, (0, 0))[0], rsb + ADJUST.get(n, (0, 0))[1]
        else:
            lsb, rsb = sbs(n)
        dx = lsb - b[0]
        adv = int(round(b[2] - b[0] + lsb + rsb))
        out[n] = (adv, dx, path)
    return out


# Hand corrections on top of the area method (letters whose white the method misreads).
ADJUST = {
    "a": (10, 0), "f": (0, 6), "r": (0, 4), "t": (0, 2),
    "one": (14, -44), "T": (6, 6), "A": (4, 4),
    # The area method sets diagonals' tips past their edges (v -8, x -10); two diagonals side by side then touched.
    "v": (10, 10), "w": (8, 8), "x": (10, 10), "y": (10, 10), "k": (0, 8),
}


def sbs(n):
    from glyphs import SB
    return SB.get(n, (40, 40))


ROUND_LC = "a c d e g o q".split()
OPEN_LC = "m n p r u".split()
KERN = [
    # (left glyphs, right glyphs, value)
    ("T", ROUND_LC + ["s"], -70), ("T", OPEN_LC + ["v", "w", "y", "z", "x"], -56), ("T", ["period", "comma", "hyphen"], -80),
    ("Y", ROUND_LC + ["s"], -76), ("Y", OPEN_LC + ["v", "w", "y", "z", "x", "i"], -48), ("Y", ["period", "comma", "hyphen"], -90),
    ("V", ROUND_LC + ["s"], -52), ("V", OPEN_LC + ["y"], -34), ("V", ["period", "comma"], -80),
    ("W", ROUND_LC + ["s"], -40), ("W", OPEN_LC + ["y"], -26), ("W", ["period", "comma"], -64),
    ("F", ROUND_LC + ["s"], -30), ("F", ["period", "comma"], -84), ("F", ["A"], -40),
    ("P", ROUND_LC + ["s"], -24), ("P", ["period", "comma"], -100), ("P", ["A"], -50),
    ("A", ["T"], -64), ("A", ["V", "Y"], -60), ("A", ["W"], -44), ("A", ["quoteright", "quotedblright"], -60),
    ("A", ["v", "w", "y"], -30),
    ("T", ["A"], -64), ("V", ["A"], -60), ("Y", ["A"], -60), ("W", ["A"], -44),
    ("L", ["T"], -80), ("L", ["V", "Y"], -70), ("L", ["W"], -50), ("L", ["quoteright", "quotedblright"], -90),
    ("L", ["y"], -30),
    ("R", ["T", "V", "W", "Y"], -20), ("K", ROUND_LC + ["y"], -20), ("k", ["o", "e", "c", "a", "d", "q"], -16),
    ("r", ["period", "comma"], -60), ("r", ["a"], -10), ("y", ["period", "comma"], -50), ("v", ["period", "comma"], -46),
    ("w", ["period", "comma"], -36), ("f", ["period", "comma"], -40), ("f", ["quoteright", "quotedblright", "question", "exclam"], 40),
    ("v", ["o", "e", "a", "c", "d", "q"], -12), ("w", ["o", "e", "a", "c", "d", "q"], -8), ("y", ["o", "e", "a", "c", "d", "q"], -12),
    (["o", "e", "c", "a", "b", "p"], ["v", "w", "y"], -12), ("o", ["x"], -8), ("x", ["o", "e", "c"], -10),
    ("quoteleft", ["A"], -60), ("quotedblleft", ["A"], -60),
    (["comma", "period"], ["quoteright", "quotedblright"], -60),
    ("one", ["one"], -30), ("seven", ["four", "period", "comma"], -50),
    ("t", ["o", "e"], -6),
    # Arms that meet at the x-height: open them up.
    (["v", "w", "x", "y", "k"], ["v", "w", "x", "y"], 14), ("r", ["s", "v", "w", "x", "y", "t"], 14), ("f", ["s", "v", "w", "y", "t", "f"], 10),
]


def kerning_fea(drawn, metrics, st):
    lines = []
    for left, right, v in KERN:
        ls = [left] if isinstance(left, str) else left
        for l in ls:
            for r in right:
                if l in drawn and r in drawn:
                    lines.append(f"    pos {l} {r} {v};")
    if not lines:
        return ""
    return "feature kern {\n" + "\n".join(lines) + "\n} kern;\n"
