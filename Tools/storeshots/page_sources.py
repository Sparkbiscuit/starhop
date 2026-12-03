#!/usr/bin/env python3
# The pictures the custom product pages' Read Screenshots frame reads (docs/marketing/app-store/screenshots.md, Custom
# product pages): plain, unbranded phone screenshots of the demo library's made-up songs, never another app's look.
#   /usr/bin/python3 Tools/storeshots/page_sources.py build/storeshots/sources
# tracklist-1.png and -2.png: a numbered tracklist, title over artist with a length (two scrolled screenshots).
# mixes.png: a notes page of mixes that worked, "Overpass > Firelight", pairs the demo library hasn't saved.
import os
import sys
from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
os.makedirs(out, exist_ok=True)   # a fresh checkout has no build/storeshots/sources (capture.sh runs this first)
SF = "/System/Library/Fonts/SFNS.ttf"
def font(size): return ImageFont.truetype(SF, size)
W, H = 1206, 2622
bg, ink, ink2, rule = (20, 21, 24), (240, 240, 245), (150, 152, 160), (44, 46, 52)

rows = [("Kalimba Rain", "Tunde Akin", "6:12"), ("Low Orbit", "Halcyon Tramway", "5:48"), ("Last Tram Home", "Neon Vestry", "6:41"),
        ("Velvet Static", "Ines Ofori-Lahn", "5:20"), ("Dovetail", "Sami Adeyolu", "6:05"), ("Iron Bloom", "Vossgarde", "5:57"),
        ("Overpass", "Hana Kurose", "6:30"), ("Signal Fire", "Rook & Lantern", "5:44"), ("Strobe Garden", "Mika Satoyama", "6:18"),
        ("Firelight", "Arlo Pennick", "5:36")]

def tracklist(first, last, title, name):
    im = Image.new("RGB", (W, H), bg); d = ImageDraw.Draw(im)
    d.text((72, 60), "9:41", font=font(50), fill=ink)
    y = 300
    if title:
        d.text((72, y), title, font=font(92), fill=ink); y += 150
        d.text((72, y), "10 songs, 1 hr", font=font(44), fill=ink2); y += 120
    for i in range(first, last):
        t, a, dur = rows[i]
        d.text((72, y + 8), f"{i + 1}", font=font(46), fill=ink2)
        d.text((170, y), t, font=font(56), fill=ink)
        d.text((170, y + 76), a, font=font(44), fill=ink2)
        d.text((W - 72, y + 8), dur, font=font(46), fill=ink2, anchor="ra")
        y += 190
        d.line((170, y - 30, W, y - 30), fill=rule, width=2)
    im.save(f"{out}/{name}")

def mixes():
    im = Image.new("RGB", (W, H), bg); d = ImageDraw.Draw(im)
    d.text((72, 60), "9:41", font=font(50), fill=ink)
    d.text((72, 300), "Mixes that worked", font=font(92), fill=ink)
    d.text((72, 450), "Friday warm-up", font=font(44), fill=ink2)
    y = 600
    for i, r in enumerate(["Overpass > Firelight", "Night Ferry > Sundial", "Weekender > Satellite Hearts", "Copper Sun > Morning Platform"]):
        d.text((72, y + 4), f"{i + 1}.", font=font(52), fill=ink2)
        d.text((160, y), r, font=font(58), fill=ink)
        y += 150
    im.save(f"{out}/mixes.png")

tracklist(0, 7, "Saturday at the Pier", "tracklist-1.png")
tracklist(5, 10, None, "tracklist-2.png")
mixes()
print(f"{out}/tracklist-1.png, tracklist-2.png, mixes.png")
