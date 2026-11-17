#!/usr/bin/env python3
"""Builds Starhop's app icon: the Rose Window, full bleed (Nick's pick, 2026-11-17; docs/design/icon.md).

    python3 -I Tools/icon/make-icon.py [--preview DIR]

The Camelot wheel as a leaded rose window filling the icon: twelve major and twelve minor panes in the key
colours, night glass in the corners, and the hop (three gold-glass stars on a painted line) at its heart. The
art lives in Tools/icon/directions.py (`rose_window_layers("hop", full=True)`); this script writes it as the
Icon Composer document App/Resources/AppIcon.icon for iOS, iPadOS and macOS:

- **Heart** (front): the gold glass, with Liquid Glass on, so the system lights it as glass.
- **Window** (middle): the panes, painted lines and lead, flat as drawn.
- **Wall** (back): the night behind, mostly covered.

iOS derives Dark, Clear and Tinted from these layers. --preview also renders all six looks with Xcode's
ictool into DIR, to check them (and 29pt) before committing. Needs rsvg-convert and Xcode.
"""
import argparse
import importlib.util
import json
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
ICON = os.path.join(ROOT, "App", "Resources", "AppIcon.icon")
FILL = "#05070D"


def load_directions():
    spec = importlib.util.spec_from_file_location("directions", os.path.join(HERE, "directions.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--preview", help="also render the six iOS 26 looks into this folder with ictool")
    args = parser.parse_args()
    if shutil.which("rsvg-convert") is None:
        sys.exit("rsvg-convert not found: brew install librsvg")
    directions = load_directions()

    shutil.rmtree(ICON, ignore_errors=True)
    os.makedirs(os.path.join(ICON, "Assets"))
    layers = directions.rose_window_layers("hop", full=True)
    for name, text in zip(("background", "middle", "front"), layers):
        directions.render(text, os.path.join(ICON, "Assets", f"{name}.png"))

    r, g, b = (int(FILL[i:i + 2], 16) / 255 for i in (1, 3, 5))

    def group(image, name, is_glass, shadow):
        return {"layers": [{"glass": is_glass, "image-name": image, "name": name}],
                "shadow": {"kind": shadow, "opacity": 0.5 if shadow != "none" else 0},
                "translucency": {"enabled": False, "value": 0}}

    icon = {
        "fill": {"solid": f"srgb:{r:.5f},{g:.5f},{b:.5f},1.00000"},
        # Groups run front to back.
        "groups": [group("front.png", "Heart", True, "neutral"), group("middle.png", "Window", False, "neutral"),
                   group("background.png", "Wall", False, "none")],
        "supported-platforms": {"squares": "shared"},
    }
    with open(os.path.join(ICON, "icon.json"), "w") as f:
        json.dump(icon, f, indent=2, sort_keys=True)
        f.write("\n")
    print(f"wrote {os.path.relpath(ICON, ROOT)}")

    if args.preview:
        os.makedirs(args.preview, exist_ok=True)
        for rendition in directions.RENDITIONS:
            for platform in ("iOS", "macOS"):
                out = os.path.join(args.preview, f"{platform}-{rendition}.png")
                subprocess.run([directions.ICTOOL, ICON, "--export-image", "--output-file", out, "--platform", platform,
                                "--rendition", rendition, "--width", "1024", "--height", "1024", "--scale", "1"],
                               capture_output=True, check=True)
        print(f"previews in {args.preview}")


if __name__ == "__main__":
    main()
