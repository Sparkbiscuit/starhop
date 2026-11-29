"""Round 6: one face (docs/marketing/store/promo.md, "Round 6"). Nick on round 5: "If all of the round 5 typefaces
were combined and also slightly closer to sf pro and ny bold, we could have a winner (but more sf than ny)".

So: round 5's three on D2 finished (E1's shear on every end, E2's single-storey a, E3's weight and spacing), then
moved part of the way toward proportions measured from SF Pro, with a touch of New York Bold's contrast. Only
numbers were measured (widths, apertures, stem and bar thickness, the o's squareness, from rendered glyphs); no
Apple outline is traced, edited or interpolated. Every letter is still drawn by r4.py's contours.
"""
import r5

# Round 5's three in one. One change to E1's shear: an end on the lower right leans the other way ("radius"). Under
# one blade the e's lower end is cut along its stroke, not across it, so its tip always lands under the bar and the
# e stays shut whatever its opening (round 5's E1 measured 0.03 x-heights; SF 0.13). Leaning with the radius cuts
# it across, the c gets a mirrored pair of ends, and the s, a, r, f, j and the t's top keep E1's blade. And a floor
# under the spacing: at E3's tightness the open letters (v, w, x, y, the s, the c's tips) met their neighbours.
COMBINED = r5.BASE.but(term="slant", slant=24, lean="radius", a_single=True, V=150, H=122, CV=160, CH=130, o_w=516,
                       n_w=462, sb=44, csb=54, floor=10, rnd=6)

# Where SF Pro sits (Semibold to Bold, measured against its x-height and set in our units, X = 520), with New York
# Bold's thinner bars. SF's x-height and cap height already match ours, and its o's width matches E3's.
TOWARD = dict(
    e=2.2,            # SF's rounds: about 2.2 (ours 2.7, the squircle)
    n_w=483,          # n 0.93 x-heights wide (ours 0.89)
    s_w=0.888,        # s 0.88 x-heights wide (ours 0.83)
    a_bowl_w=0.87,    # the single-storey a about 0.95 x-heights wide (E2's was 1.07)
    c_open=26,        # the c's ends where SF's opening is, by eye (the sheared tips make a measured one meaningless)
    e_open=-34,       # the e's end likewise
    H=114, CH=122,    # bars 0.76 of the stems: SF's 0.80, a touch of New York's contrast
    sb=48, csb=58,    # SF's sidebearings, a little looser than E3's
)


def toward(sp, k, name):
    """sp moved k of the way to TOWARD."""
    kw = {}
    for key, t in TOWARD.items():
        v = getattr(sp, key)
        if v is None:
            v = sp.bowl_k   # the d's bowl
        kw[key] = v + (t - v) * k
    return sp.but(name=name, **kw)


SPECS = {
    "f1": toward(COMBINED, 0.3, "F1"),
    "f2": toward(COMBINED, 0.6, "F2"),
}
# Tried and not shown: the three combined as they were (no move toward SF), and F2 under E1's one blade with its e
# opened as far as that blade allows (an end any lower and the cut steps into the stroke).
TRIED = {
    "combined": COMBINED.but(name="Combined"),
    "blade": SPECS["f2"].but(name="Blade", lean="blade", e_open=-56),
}
