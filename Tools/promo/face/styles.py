"""The cuts tried. One skeleton, one nib, the same terminals (cut on New York's near-vertical angles); they differ
in how the stems finish, which is where the serif cue lives."""
from glyphs import Style

STYLES = {
    # Stem ends widen a little into a flat cut, as a carved letter's do.
    "flare": Style("flare", flare=(1.12, 64)),
    # Small bracketed wedges at the feet and heads of the stems: New York's serifs, cut down to a hint.
    "wedge": Style("wedge", wedge=(20, 34)),
    # Plain stems, as SF's; the cue is only the terminals and a little more contrast.
    "cut": Style("cut", H=80, CH=86),
}
for k, s in STYLES.items():
    s.label = {"flare": "Flare", "wedge": "Wedge", "cut": "Cut"}[k]
