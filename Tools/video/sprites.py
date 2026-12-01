#!/usr/bin/env python3
"""The app's own pixels for the film: the Jot sheet, cut from the real demo capture, in pieces it can animate.

    /usr/bin/python3 Tools/video/sprites.py <07-jot-down.png> <out dir>

The capture is Tools/storeshots' Jot sheet with the keyboard down (`-StarhopDemoStore YES`, Velvet Static into
Dovetail, four flames set), 1206 x 2622. The film shows that sheet as a piece on the sky, as the store frames show
screens: the sheet from its top edge to the note field, its own corner radius at the top and the same radius at the
cut, no status bar. So the flames can fill and Save can turn to its checkmark, the flame row and Save's word are
lifted out and painted over with the sheet's and the button's own colours, and kept as pieces of their own, clear
round the glyph so they can scale and cross over each other as the app's symbol transitions do:

- jot-sheet.png: the sheet, its flames and Save's word gone; jot.json: where each piece sits on it.
- flame-on.png, flame-off.png: a set flame (StarGold) and an unset one (ink3), each alone.
- save-word.png: Save's word (StarGold) alone.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

TOP, BOTTOM = 187, 1160          # the sheet's top edge; just above the note field (1190)
RADIUS = 112                     # the sheet's corner, measured off the capture
FLAMES_X = [55, 187, 319, 451, 583]   # each flame's left edge; 62 wide, 908 to 989 tall
FLAME_Y, FLAME_W, FLAME_H = 908, 63, 82
SAVE = (995, 277, 1113, 325)     # Save's word, with a margin
SHEET_BG = (6, 9, 17)
PILL_BG = (36, 40, 50)
GOLD = (247, 184, 61)            # StarGold, the set flames and Save
INK3 = (111, 117, 129)           # ink3, the unset flames


def lift(px, bg, ref):
    """A glyph drawn in `ref` on a flat `bg`, alone: how far each pixel has gone from bg toward ref is its coverage."""
    f = px.astype(float)
    bg, ref = np.array(bg, float), np.array(ref, float)
    d = ref - bg
    alpha = np.clip(((f - bg) @ d) / (d @ d), 0, 1)
    rgba = np.dstack([np.broadcast_to(ref, f.shape), alpha * 255]).astype(np.uint8)   # PNG alpha is straight
    return Image.fromarray(rgba)


def main(src, out):
    os.makedirs(out, exist_ok=True)
    full = Image.open(src).convert("RGB")
    a = np.asarray(full).copy()
    pad = 10
    fy0 = FLAME_Y - pad
    on = a[fy0:fy0 + FLAME_H + 2 * pad, FLAMES_X[0] - pad:FLAMES_X[0] + FLAME_W + pad]
    off = a[fy0:fy0 + FLAME_H + 2 * pad, FLAMES_X[4] - pad:FLAMES_X[4] + FLAME_W + pad]
    save = a[SAVE[1]:SAVE[3], SAVE[0]:SAVE[2]]
    lift(on, SHEET_BG, GOLD).save(os.path.join(out, "flame-on.png"))
    lift(off, SHEET_BG, INK3).save(os.path.join(out, "flame-off.png"))
    lift(save, PILL_BG, GOLD).save(os.path.join(out, "save-word.png"))
    for x in FLAMES_X:
        a[FLAME_Y - pad:FLAME_Y + FLAME_H + pad, x - pad:x + FLAME_W + pad] = SHEET_BG
    a[SAVE[1]:SAVE[3], SAVE[0]:SAVE[2]] = PILL_BG
    sheet = Image.fromarray(a[TOP:BOTTOM]).convert("RGBA")
    mask = Image.new("L", sheet.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sheet.width - 1, sheet.height - 1], radius=RADIUS, fill=255)
    sheet.putalpha(mask)
    sheet.save(os.path.join(out, "jot-sheet.png"))
    geo = dict(
        size=[sheet.width, sheet.height], radius=RADIUS,
        flames=[[x + FLAME_W / 2, FLAME_Y - TOP + FLAME_H / 2] for x in FLAMES_X],
        flameSprite=[on.shape[1], on.shape[0]],
        save=[(SAVE[0] + SAVE[2]) / 2, (SAVE[1] + SAVE[3]) / 2 - TOP], saveSprite=[save.shape[1], save.shape[0]],
    )
    with open(os.path.join(out, "jot.json"), "w") as f:
        json.dump(geo, f)
    print("sprites:", sheet.size, "sheet,", len(FLAMES_X), "flames, Save")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
