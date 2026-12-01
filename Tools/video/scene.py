#!/usr/bin/env python3
"""The film's scene: the storyboards' galaxy, cast and cameras, as data for the renderer (Tools/video/film.swift).

    python3 -I Tools/video/scene.py [out.json]      # default build/video/scene.json

The boards (Tools/promo/storyboard/previz.py and frames.py) drew one 3D disc galaxy in the Star Map's language, with
the demo library's songs on its stars. The film is those boards in motion, so it takes the very same sky: the same
seed, the same stars, lines and clouds, the same names on the same stars, and each board frame's camera as a key the
film moves between. Nothing here is drawn; film.swift draws it at full size, frame by frame.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "Tools", "promo", "storyboard"))

import frames as fr  # noqa: E402
import previz as pz  # noqa: E402


class Key:
    """A board camera, kept as the numbers it was made from so the film can move between them."""

    def __init__(self, pos, look, fov=40.0, w=960, h=540, roll=0.0, shift=None, raise_tall=True):
        cam = pz.Cam(pos, look, fov=fov, w=w, h=h, roll=roll, shift=shift, raise_tall=raise_tall)
        self.cam = cam
        dist = pz.norm(pz.sub(look, pos))
        # Cam may raise a tall frame's camera; keep the look point at the same distance along its forward axis.
        self.data = dict(pos=list(cam.pos), look=list(pz.add(cam.pos, pz.mul(cam.f, dist))), fov=fov, roll=roll,
                         shift=cam.shift)

    def project(self, p):
        return self.cam.project(p)


def keys(w, h):
    fr.Cam = Key            # pair_view, star_view and wide build their cameras through this name
    P = fr.P
    V, D, T, PATH = fr.VELVET, fr.DOVE, fr.TIDE, fr.PATH
    out = {
        # Social v3, frame by frame (Tools/promo/storyboard/frames.py, the 9:16 shots).
        "jot": fr.pair_view(P(V), P(D), w, h, sep=0.52, el=42, y=0.73, x=0.47),
        "saved": fr.pair_view(P(V), P(D), w, h, sep=0.56, el=40, y=0.7),
        "line": fr.pair_view(P(V), P(D), w, h, sep=0.17, el=50, y=0.55),
        "map": fr.wide(w, h),
        "top": fr.wide(w, h, top=True),
        "trynext": fr.star_view(P(V), w, h, dist=4.0, el=46, turn=0.4, x=0.5, y=0.66),
        "request": fr.pair_view(P(V), P(T), w, h, sep=0.56, el=58, y=0.6, x=0.52),
        "booth": fr.pair_view(P(PATH[1]), P(PATH[2]), w, h, sep=0.42, el=46, x=0.46, y=0.76),
        "mixed": fr.pair_view(P(PATH[2]), P(PATH[3]), w, h, sep=0.42, el=46, x=0.46, y=0.76),
    }
    return {k: v.data for k, v in out.items()}


def main(out):
    G = pz.G
    names = fr.NAMES
    songs = []
    for i, (p, col) in enumerate(G.songs):
        title = names[i]
        slug, artist, key, bpm = fr.DEMO[title]
        songs.append(dict(p=list(p), col=col, name=title, artist=artist, key=key, bpm=bpm, slug=slug,
                          keyCol=fr.key_colour(key)))
    data = dict(
        songs=songs,
        dust=[dict(p=list(p), col=c, br=b) for p, c, b in G.dust],
        clouds=[dict(c=list(c), r=r, col=col, op=op) for c, r, col, op in G.clouds],
        edges=[list(e) for e in G.edges],
        cast=dict(velvet=fr.VELVET, dove=fr.DOVE, tide=fr.TIDE, path=fr.PATH, tryNext=fr.TRY, set=fr.SET),
        keys=keys(1080, 1920),
        gold=pz.GOLD,
        covers=os.path.join(ROOT, "Tools", "storeshots", "demo", "covers"),
    )
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w") as f:
        json.dump(data, f, indent=None, separators=(",", ":"))
    print("wrote", os.path.relpath(out, ROOT), len(songs), "songs,", len(data["dust"]), "dust,", len(data["clouds"]),
          "clouds,", len(data["edges"]), "lines; path", [names[k] for k in fr.PATH])


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "video", "scene.json"))
