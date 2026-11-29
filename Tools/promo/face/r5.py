"""Round 5: D2 Vega refined (docs/marketing/store/promo.md, "Round 5"). Each refinement is Vega's Spec with one
clear move, and all of them carry the same finish over round 4's Vega.
    Tools/promo/face/build.sh --r5 [spec ...]    writes fonts/r5/StarhopR5-<Name>.otf
"""
import r4

VEGA = r4.SPECS["vega"]

# Round 4's Vega, finished: counters meet the stems smoothly (no bitten corners in n, m, h, d, p, q, a), and the t's
# foot and the j's tail are wide enough for a real counter (no slit). Spaced from the ink inside the x-height, so
# the j's tail tucks under its neighbour (build4.space).
BASE = VEGA.but(rnd=5, kappa=2, hook_w=0.74)

SPECS = {
    "base": BASE.but(name="Base"),
    # E1, character: every end cut on one line at the t's top's angle (r4.cut_end's "slant" rule), not level.
    "sheared": BASE.but(name="Sheared", term="slant", slant=24),
    # E2, character in one letter: a single-storey a, built like the o, d and q.
    "round_a": BASE.but(name="RoundA", a_single=True),
    # E3, presence: a display weight near A's (stems 15% heavier), spaced tighter as display type is.
    "display": BASE.but(name="Display", V=150, H=122, CV=160, CH=130, o_w=516, n_w=462, sb=44, csb=54),
}

# Tried for round 5 and not shown (promo.md, "Round 5"). Build one with build4.build(key, r5.TRIED).
TRIED = {
    # The squircle pushed: at e 3.1 and up it reads as the stock sci-fi face, the space cliché.
    "squarer": BASE.but(name="Squarer", e=3.4, o_w=516, dot="squircle"),
    # Thick stems, thin bars: reads industrial, not ours.
    "contrast": BASE.but(name="Contrast", V=146, H=80, CV=156, CH=86, into=0.8),
    # 90% wide: a condensed DIN, more generic, not less.
    "narrow": BASE.but(name="Narrow", o_w=452, n_w=410, v_w=428, k_w=414, s_w=0.86, sb=52),
    # A gentler shear (14 and 18 degrees): too close to level to read as a move.
    "sheared18": BASE.but(name="Sheared18", term="slant", slant=18),
}
