#!/usr/bin/env python3
"""Famous sets as skies (docs/marketing/playbook/push.md): a real DJ set's tracklist drawn as a Starhop sky.

Turns a researched tracklist CSV into a folder the app's demo store can load, so the art director can render the
set's sky with the app's own debug flags (App/Debug/DebugLaunch.swift):

  xcrun simctl launch <device> com.christoforakis.starhop -StarhopDemoStore YES \\
      -StarhopDemoStoreDir <folder> -StarhopSkyBanner <out.png>      # the sky, no chrome
  ... -StarhopShareCard <out.png> (with ShareCardDebug's set flags)  # the set as a share card

The CSV (build/marketing/sets/<slug>.csv, git-ignored) has one comment line naming the set, then the header
position,artist,title,version,key,wheel,bpm,source_url,notes
with `wheel` the key on the wheel (1A to 12B) and `bpm` a number; either may be blank when no source had it.

Writes <out>/Starhop Demo.segue.json (the name DemoStore looks for): every track with its key and BPM, a
transition from each track to the next in set order (a song played twice links from where it was), and one set
holding the tracklist in order, named after the set. Real artists and titles, so nothing here goes public
without the art director's gate and Nick's yes on the format; no covers (the sky shows none).

Run: python3 Tools/promo/sets/make_set.py build/marketing/sets/<slug>.csv [--out build/marketing/sets/<slug>]
"""
import csv
import json
import pathlib
import re
import sys
from datetime import datetime, timezone

# Wheel number to pitch class: A is minor, B is major (as Tools/storeshots/demo/make_demo.py).
WHEEL_A = {1: 8, 2: 3, 3: 10, 4: 5, 5: 0, 6: 7, 7: 2, 8: 9, 9: 4, 10: 11, 11: 6, 12: 1}
WHEEL_B = {1: 11, 2: 6, 3: 1, 4: 8, 5: 3, 6: 10, 7: 5, 8: 0, 9: 7, 10: 2, 11: 9, 12: 4}
STAMP = 1796256000000  # 2026-12-03, a fixed time so the file is the same every run


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:48] or "track"


def key_of(wheel):
    m = re.fullmatch(r"\s*(\d{1,2})\s*([ABab])\s*", wheel or "")
    if not m or not 1 <= int(m.group(1)) <= 12:
        return None
    n, letter = int(m.group(1)), m.group(2).upper()
    return {"tonic": (WHEEL_A if letter == "A" else WHEEL_B)[n], "mode": "minor" if letter == "A" else "major"}


def read(path):
    lines = pathlib.Path(path).read_text(encoding="utf-8").splitlines()
    title = next((l.lstrip("# ").strip() for l in lines if l.startswith("#")), pathlib.Path(path).stem)
    rows = list(csv.DictReader(l for l in lines if not l.startswith("#") and l.strip()))
    if not rows:
        sys.exit(f"{path}: no tracks")
    rows.sort(key=lambda r: float(r.get("position") or 0))
    return title, rows


def build(title, rows):
    tracks, ids, order, links, missing = [], {}, [], [], []
    for r in rows:
        name = (r.get("title") or "").strip()
        version = (r.get("version") or "").strip()
        if version and version.lower() not in name.lower():
            name = f"{name} ({version})"
        artist = (r.get("artist") or "").strip()
        ident = (artist.lower(), name.lower())
        if ident not in ids:  # a song played twice is one star
            tid = f"demo:{len(ids) + 1:02d}-{slug(name)}"
            ids[ident] = tid
            analysis = {"version": 1, "duration": 30}
            bpm = (r.get("bpm") or "").strip()
            if bpm:
                analysis["bpm"], analysis["bpmConfidence"] = round(float(bpm), 1), 0.95
            key = key_of(r.get("wheel"))
            if key:
                analysis["key"], analysis["keyConfidence"] = key, 0.95
            if not bpm or not key:
                missing.append(f"{artist} - {name}")
            tracks.append({"id": tid, "title": name, "artist": artist, "analysis": analysis, "tags": [],
                           "origin": {"kind": "manual"}, "addedAt": STAMP, "updatedAt": STAMP})
        order.append(ids[ident])
    seen = set()
    for a, b in zip(order, order[1:]):
        if a == b or (a, b) in seen:
            continue
        seen.add((a, b))
        links.append({"id": f"ln:set{len(links)}", "from": a, "to": b, "kind": "transition", "rating": 4,
                      "status": "played", "createdAt": STAMP, "updatedAt": STAMP})
    name = title.split(",")[0].strip()[:60]
    the_set = {"id": "set:famous", "name": name, "notes": title, "createdAt": STAMP, "updatedAt": STAMP,
               "items": [{"id": f"item:{i}", "trackId": t} for i, t in enumerate(order)]}
    library = {"app": "segue", "version": 1,
               "exportedAt": datetime.fromtimestamp(STAMP / 1000, timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z"),
               "tracks": tracks, "links": links, "sets": [the_set], "ideas": []}
    return library, missing


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    src = pathlib.Path(sys.argv[1])
    out = pathlib.Path(sys.argv[sys.argv.index("--out") + 1]) if "--out" in sys.argv else src.with_suffix("")
    title, rows = read(src)
    library, missing = build(title, rows)
    out.mkdir(parents=True, exist_ok=True)
    (out / "Starhop Demo.segue.json").write_text(json.dumps(library, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{title}: {len(library['tracks'])} songs, {len(library['links'])} transitions -> {out}/Starhop Demo.segue.json")
    if missing:
        print(f"missing a key or BPM ({len(missing)}): " + "; ".join(missing))
