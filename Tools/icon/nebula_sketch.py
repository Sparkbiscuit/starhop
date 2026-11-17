#!/usr/bin/env python3
"""A still sketch of the Star Map's Wheel drawn as nebulae (docs/design/desk/2026-11-17-nebula.md), for the
design canvas. Not app code: the app renders its own field. Uses the song counts per key from Nick's library
as the web's Wheel showed them (shots/web/d-wheel.png), and placeholder star positions.

    python3 -I Tools/icon/nebula_sketch.py      # writes build/icon/nebula-wheel.png
"""
import math
import os
import random
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "build", "icon", "nebula-wheel.png")
W = 1200
C = W / 2
R = 430

# KeyPalette dark values, Camelot 1 first: (A, B).
KEYS = [("0BC7A6", "71E6C9"), ("68C36D", "9DE29F"), ("A8B532", "CBD77D"), ("D6A20A", "F0C871"),
        ("F28E42", "FEBE92"), ("FB817A", "FFBAB3"), ("F37FB0", "FFB5D1"), ("DA87DE", "F4B4F7"),
        ("B296FF", "D1C4FE"), ("81A8FF", "B6CEFF"), ("22B8FB", "95D7FF"), ("0DC1D0", "61E3F1")]
# Songs per key in Nick's library, from the web's Wheel.
COUNT_B = {12: 2, 2: 2, 3: 1, 5: 2, 6: 1, 8: 3, 10: 1, 11: 7}
COUNT_A = {1: 2, 2: 1, 5: 2, 6: 3, 8: 2, 10: 1, 11: 2}


def pol(r, deg):
    a = math.radians(deg - 90)
    return C + r * math.cos(a), C + r * math.sin(a)


def main():
    rng = random.Random(4)
    defs, clouds, stars, codes = [], [], [], []
    blob_id = 0

    def blob(x, y, radius, colour, peak):
        nonlocal blob_id
        blob_id += 1
        defs.append(
            f'<radialGradient id="g{blob_id}" gradientUnits="userSpaceOnUse" cx="{x:.1f}" cy="{y:.1f}" r="{radius * 2.4:.1f}">'
            f'<stop offset="0" stop-color="#{colour}" stop-opacity="{peak:.3f}"/>'
            f'<stop offset="0.25" stop-color="#{colour}" stop-opacity="{peak * 0.62:.3f}"/>'
            f'<stop offset="0.5" stop-color="#{colour}" stop-opacity="{peak * 0.2:.3f}"/>'
            f'<stop offset="1" stop-color="#{colour}" stop-opacity="0"/></radialGradient>'
        )
        clouds.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{radius * 2.4:.1f}" fill="url(#g{blob_id})"/>')

    for n in range(1, 13):
        phi = (n % 12) * 30
        for mode, counts, r_mid, band, scale in (("B", COUNT_B, 0.87, 0.11, 1.0), ("A", COUNT_A, 0.57, 0.11, 0.85)):
            colour = KEYS[n - 1][1 if mode == "B" else 0]
            count = counts.get(n, 0)
            peak = (0.04 + 0.035 * min(count, 6)) * scale * 2.2   # x2.2: the noise below takes about half away
            krng = random.Random(n * 10 + (mode == "B"))
            x, y = pol(r_mid * R, phi)
            blob(x, y, 0.15 * R, colour, peak)
            for s in (-1, 1):
                sx, sy = pol((r_mid + s * krng.uniform(0.01, 0.04)) * R, phi + s * krng.uniform(6, 10))
                blob(sx, sy, krng.uniform(0.08, 0.11) * R, colour, peak * 0.8)
            for i in range(count):
                rr = (r_mid + rng.uniform(-band, band) * 0.8) * R
                px, py = pol(rr, phi + rng.uniform(-11, 11))
                blob(px, py, 0.07 * R, colour, 0.09)
                size = rng.choice([4, 5, 6])
                stars.append(
                    f'<circle cx="{px:.1f}" cy="{py:.1f}" r="{size * 3:.1f}" fill="#{colour}" fill-opacity="0.18" filter="url(#bloom)"/>'
                    f'<circle cx="{px:.1f}" cy="{py:.1f}" r="{size}" fill="url(#core{n}{mode})"/>'
                )
            defs.append(f'<radialGradient id="core{n}{mode}"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.95"/>'
                        f'<stop offset="0.3" stop-color="#FFFFFF" stop-opacity="0.95"/><stop offset="0.7" stop-color="#{colour}"/>'
                        f'<stop offset="1" stop-color="#{colour}"/></radialGradient>')
        cx_, cy_ = pol(1.04 * R + 26, phi)
        codes.append(f'<text x="{cx_:.1f}" y="{cy_ + 5:.1f}" text-anchor="middle" font-family="Menlo" font-size="17" '
                     f'font-weight="600" fill="#{KEYS[n - 1][1]}" fill-opacity="0.6">{n}B</text>')
        tx, ty = pol(1.04 * R, phi)
        ux, uy = pol(1.04 * R + 8, phi)
        codes.append(f'<line x1="{tx:.1f}" y1="{ty:.1f}" x2="{ux:.1f}" y2="{uy:.1f}" stroke="#FFFFFF" stroke-opacity="0.18" stroke-width="1.5"/>')

    noise = (
        '<filter id="wisps" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">'
        '<feTurbulence type="fractalNoise" baseFrequency="0.0045" numOctaves="4" seed="9" result="n"/>'
        '<feColorMatrix in="n" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  1.9 0 0 0 -0.55" result="m"/>'
        '<feComposite in="SourceGraphic" in2="m" operator="in"/></filter>'
        '<filter id="bloom" x="-1" y="-1" width="3" height="3"><feGaussianBlur stdDeviation="5"/></filter>'
        '<radialGradient id="sky" cx="0.5" cy="0.5" r="0.7"><stop offset="0" stop-color="#0A0F1C"/><stop offset="1" stop-color="#05070D"/></radialGradient>'
    )
    field = "".join(f'<circle cx="{rng.uniform(0, W):.1f}" cy="{rng.uniform(0, W):.1f}" r="{rng.uniform(0.6, 1.4):.1f}" '
                    f'fill="#FFFFFF" fill-opacity="{rng.uniform(0.08, 0.3):.2f}"/>' for _ in range(260))
    body = (
        f'<rect width="{W}" height="{W}" fill="url(#sky)"/>{field}'
        f'<g filter="url(#wisps)" style="mix-blend-mode: screen">{"".join(clouds)}</g>'
        f'<circle cx="{C}" cy="{C}" r="{1.04 * R:.1f}" fill="none" stroke="#FFFFFF" stroke-opacity="0.08" stroke-width="1.2"/>'
        + "".join(codes) + "".join(stars)
    )
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" viewBox="0 0 {W} {W}"><defs>{noise}{"".join(defs)}</defs>{body}</svg>'
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    subprocess.run(["rsvg-convert", "-o", OUT], input=svg.encode(), check=True)
    print(f"wrote {os.path.relpath(OUT, ROOT)}")


if __name__ == "__main__":
    main()
