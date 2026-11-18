#!/usr/bin/env python3
"""Writes Starhop's colour tokens as asset-catalog colour sets (docs/design/m0-screens.md, Tokens).

    python3 -I Tools/tokens/make-colorsets.py

Each token gets Any (light), Dark, and High Contrast variants of both, in sRGB, under
App/Resources/Assets.xcassets/<Name>.colorset. Edit the table here, never the JSON by hand, then rerun.

The High Contrast values the spec doesn't give are chosen here: hairlines go to 30% (the spec), ink2 and
ink3 step further from the background, goldText deepens on light; everything else keeps its value.
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CATALOG = os.path.join(ROOT, "App", "Resources", "Assets.xcassets")

# name: (light, dark, light high contrast, dark high contrast). A colour is "RRGGBB" or ("RRGGBB", alpha).
TOKENS = {
    "NightNavy": ("F5F7FB", "060911", "F5F7FB", "060911"),
    "Surface1": ("FFFFFF", "0E1420", "FFFFFF", "0E1420"),
    "Surface2": ("E9EDF4", "171E2C", "E9EDF4", "171E2C"),
    "Surface3": ("DCE1EA", "232B3C", "DCE1EA", "232B3C"),
    "Hairline": (("000000", 0.10), ("FFFFFF", 0.10), ("000000", 0.30), ("FFFFFF", 0.30)),
    "Ink2": ("515866", "A5ABB8", "3F4552", "C4C9D4"),
    "Ink3": ("808693", "6F7581", "646A77", "8E94A0"),
    "StarGold": ("F7B83D", "F7B83D", "F7B83D", "F7B83D"),
    "GoldText": ("8D5E04", "F7B83D", "7A5003", "F7B83D"),
    "GoldInk": ("261704", "261704", "261704", "261704"),
    "BandGood": ("03703F", "61DA92", "03703F", "61DA92"),
    "BandTrick": ("A44C04", "FF9044", "A44C04", "FF9044"),
    "BandHard": ("9B4153", "D68D98", "9B4153", "D68D98"),
    # iPad's sidebar: the selected row's gold label on the light selection (#D8DADC, where goldText is
    # 4.0:1; this is 5.0:1). Dark keeps starGold.
    "SidebarGold": ("7A5003", "F7B83D", "6B4602", "F7B83D"),
    # iOS and iPadOS only (project.yml leaves the Mac's accent unset, call 6): gold text and glyphs.
    "AccentColor": ("8D5E04", "F7B83D", "7A5003", "F7B83D"),
    # The launch screen: the map is the first screen and is always night, in light mode too.
    "LaunchNight": ("060911", "060911", "060911", "060911"),
    # Booth (docs/design/booth.md, Type and colour): the one place the night goes fully black, with white
    # titles (21:1) and a light grey for notes and facts (13:1). Booth is dark in every appearance.
    "BoothBlack": ("000000", "000000", "000000", "000000"),
    "BoothInk": ("FFFFFF", "FFFFFF", "FFFFFF", "FFFFFF"),
    "BoothInk2": ("C9CED8", "C9CED8", "DDE1E8", "DDE1E8"),
}


def component(value):
    hex_colour, alpha = value if isinstance(value, tuple) else (value, 1.0)
    return {
        "color-space": "srgb",
        "components": {
            "alpha": f"{alpha:.3f}",
            "blue": "0x" + hex_colour[4:6].upper(),
            "green": "0x" + hex_colour[2:4].upper(),
            "red": "0x" + hex_colour[0:2].upper(),
        },
    }


def colorset(light, dark, light_hc, dark_hc):
    dark_appearance = {"appearance": "luminosity", "value": "dark"}
    high = {"appearance": "contrast", "value": "high"}
    return {
        "colors": [
            {"color": component(light), "idiom": "universal"},
            {"appearances": [dark_appearance], "color": component(dark), "idiom": "universal"},
            {"appearances": [high], "color": component(light_hc), "idiom": "universal"},
            {"appearances": [dark_appearance, high], "color": component(dark_hc), "idiom": "universal"},
        ],
        "info": {"author": "xcode", "version": 1},
    }


def main():
    for name, values in TOKENS.items():
        folder = os.path.join(CATALOG, name + ".colorset")
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "Contents.json"), "w") as f:
            json.dump(colorset(*values), f, indent=2, separators=(",", " : "))
            f.write("\n")
    print(f"wrote {len(TOKENS)} colour sets")


if __name__ == "__main__":
    main()
