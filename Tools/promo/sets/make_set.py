#!/usr/bin/env python3
"""Famous sets as skies (docs/marketing/playbook/skies.md): a real DJ set lit as a route through that DJ's crate.

A set alone draws as one line. So the sky is the DJ's crate: every track from several of their documented sets
around the same time, with the real transitions from each, and the famous set lit as the route through it.
Nothing is invented: every star is a track they played, every line a transition they played.

Turns researched tracklist CSVs into a folder the app's demo store can load, for the art director to render with
the app's own debug flags (App/Debug/DebugLaunch.swift, App/Debug/SkyBanner.swift):

  xcrun simctl launch <device> com.christoforakis.starhop -StarhopDemoStore YES \\
      -StarhopDemoStoreDir <folder> -StarhopSkyBanner <out.png> \\
      -StarhopSkyBannerRoute "$(cat <folder>/route.txt)"

Each CSV (build/marketing/sets/*.csv, git-ignored) has one comment line naming the set, then the header
position,artist,title,version,key,wheel,bpm,source_url,notes
with `wheel` the key on the wheel (1A to 12B) and `bpm` a number; either may be blank when no source had it.

Writes into <out>:
- `Starhop Demo.segue.json` (the name DemoStore looks for): every track once, with its key and BPM; a transition
  for each step of each set (a song played twice links from where it was); each set in order, named after it.
- `route.txt`: the featured set's titles joined with "|", for -StarhopSkyBannerRoute, once every stop checks out.

The route flag finds each stop as the first song, in song-ID order, whose title contains the text, any case
(NetworkModel.songID(matching:)). So song IDs (four digits, so string order is number order) are numbered shortest title first (a route stop first among equal
titles): a title held inside a longer one, like "Strings" in "Strings of Life", is always found before it. Then every
stop is checked by that same rule. A stop the rule can't find (two songs with the same title, both on the route, or a
same-titled song ahead of it) is flagged: no route.txt is written, only route-FLAGGED.txt, and the set goes back to
research. `route-check.txt` lists each stop as unique (one song holds the title) or first by ID (several do, and the
rule still finds this one).

Real artists and titles: fine in social posts, never in the app, the store or App Review material (Nick, Dec 2).

Run: python3 Tools/promo/sets/make_set.py <featured.csv> [<crate.csv> ...] [--out <folder>]
     (default folder: the featured CSV's path without .csv)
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
STAMP = 1796256000000  # 2026-12-03, fixed so the file is the same every run


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:48] or "track"


def norm(text):
    return re.sub(r"\s+", " ", text or "").strip()


def key_of(wheel):
    m = re.fullmatch(r"\s*(\d{1,2})\s*([ABab])\s*", wheel or "")
    if not m or not 1 <= int(m.group(1)) <= 12:
        return None
    n, letter = int(m.group(1)), m.group(2).upper()
    return {"tonic": (WHEEL_A if letter == "A" else WHEEL_B)[n], "mode": "minor" if letter == "A" else "major"}


def set_name(header):
    """The set's name from the CSV's header comment: "DJ | Event | date | source" (or commas) to "DJ, Event, year"."""
    parts = [p.strip() for p in (header.split("|") if "|" in header else header.split(","))]
    year = re.search(r"\b(19|20)\d\d\b", " ".join(parts[2:3])) if len(parts) > 2 else None
    return ", ".join(parts[:2] + ([year.group(0)] if year else []))


def read(path):
    lines = pathlib.Path(path).read_text(encoding="utf-8").splitlines()
    title = next((l.lstrip("# ").strip() for l in lines if l.startswith("#")), pathlib.Path(path).stem)
    rows = list(csv.DictReader(l for l in lines if not l.startswith("#") and l.strip()))
    if not rows:
        sys.exit(f"{path}: no tracks")
    rows.sort(key=lambda r: float(r.get("position") or 0))
    return title, rows


def build(sets):
    tracks, ids, info, links, seen_links, out_sets, orders, notes = [], {}, {}, [], set(), [], [], []
    for s_index, (title, rows) in enumerate(sets):
        order = []
        for r in rows:
            # A star is a song: its title as released, without the version column (researchers note remixes and
            # performance details there, like "acapella" or "vocal over Technologic"), so a remix and its original
            # share a star and no note lands on the sky. The same song by the same main artist is one star.
            name = norm(r.get("title"))
            artist = norm(r.get("artist"))
            ident = (re.split(r"\s+(?:feat\.?|ft\.?|featuring)\s+", artist.lower())[0], name.lower())
            bpm, key = norm(r.get("bpm")), key_of(r.get("wheel"))
            if ident not in ids:
                tid = f"demo:{len(ids) + 1:04d}-{slug(name)}"
                ids[ident] = tid
                analysis = {"version": 1, "duration": 30}
                if bpm:
                    analysis["bpm"], analysis["bpmConfidence"] = round(float(bpm), 1), 0.95
                if key:
                    analysis["key"], analysis["keyConfidence"] = key, 0.95
                info[ident] = (name, key, bpm)
                tracks.append({"id": tid, "title": name, "artist": artist, "analysis": analysis, "tags": [],
                               "origin": {"kind": "manual"}, "addedAt": STAMP, "updatedAt": STAMP})
            else:
                # A later row fills what an earlier one lacked (a remix row often has no key; its original does).
                track = next(t for t in tracks if t["id"] == ids[ident])
                a = track["analysis"]
                if bpm and "bpm" not in a:
                    a["bpm"], a["bpmConfidence"] = round(float(bpm), 1), 0.95
                if key and "key" not in a:
                    a["key"], a["keyConfidence"] = key, 0.95
                    info[ident] = (info[ident][0], key, info[ident][2])
                elif key and key != a.get("key"):
                    notes.append(f"key differs between sets, kept the first: {artist} - {name}")
            order.append(ids[ident])
        for a, b in zip(order, order[1:]):
            if a != b and (a, b) not in seen_links:
                seen_links.add((a, b))
                links.append({"id": f"ln:set{len(links)}", "from": a, "to": b, "kind": "transition", "rating": 4,
                              "status": "played", "createdAt": STAMP, "updatedAt": STAMP})
        out_sets.append({"id": f"set:{s_index}", "name": set_name(title), "notes": title,  # whole: the share card wraps names at words
                         "createdAt": STAMP, "updatedAt": STAMP,
                         "items": [{"id": f"item:{s_index}-{i}", "trackId": t} for i, t in enumerate(order)]})
        orders.append(order)
    for t in tracks:
        if "key" not in t["analysis"] or "bpm" not in t["analysis"]:
            notes.append(f"missing a key or BPM: {t['artist']} - {t['title']}")
    notes = sorted(set(notes), key=notes.index)
    # Renumber: shortest title first, route stops first among equal titles, then first appearance (see the top).
    route_ids = set(orders[0])
    appearance = {t["id"]: i for i, t in enumerate(tracks)}
    ranked = sorted(tracks, key=lambda t: (len(t["title"].lower()), t["id"] not in route_ids, appearance[t["id"]]))
    if len(ranked) >= 10000:  # IDs are padded to four digits so string order is number order
        sys.exit(f"{len(ranked)} songs: more than the four-digit IDs keep in order")
    renumber = {t["id"]: f"demo:{i + 1:04d}-{slug(t['title'])}" for i, t in enumerate(ranked)}
    for t in tracks:
        t["id"] = renumber[t["id"]]
    tracks.sort(key=lambda t: t["id"])
    for l in links:
        l["from"], l["to"] = renumber[l["from"]], renumber[l["to"]]
    for s_ in out_sets:
        for it in s_["items"]:
            it["trackId"] = renumber[it["trackId"]]
    orders = [[renumber[t] for t in o] for o in orders]
    library = {"app": "segue", "version": 1,
               "exportedAt": datetime.fromtimestamp(STAMP / 1000, timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z"),
               "tracks": tracks, "links": links, "sets": out_sets, "ideas": []}
    # The route: the featured set's titles in order, a song played twice in a row once.
    title_of = {t["id"]: t["title"] for t in tracks}
    stops = [t for i, t in enumerate(orders[0]) if i == 0 or t != orders[0][i - 1]]
    route = [title_of[t] for t in stops]
    # The app's rule, exactly: the first song in ID order whose title contains the text, any case.
    sorted_ids = sorted(title_of)
    check, flagged = [], False
    for sid in stops:
        needle = title_of[sid].lower()
        holders = [i for i in sorted_ids if needle in title_of[i].lower()]
        if holders[0] != sid:
            flagged = True
            check.append(f"FLAG  {title_of[sid]}: the route flag would find {title_of[holders[0]]!r} ({holders[0]}) first")
        elif len(holders) == 1:
            check.append(f"unique       {title_of[sid]}")
        else:
            check.append(f"first by ID  {title_of[sid]} (also in: " + "; ".join(title_of[i] for i in holders[1:]) + ")")
    shared = len(set(orders[0]) & set(t for o in orders[1:] for t in o))
    return library, route, shared, notes, check, flagged


if __name__ == "__main__":
    args = [a for a in sys.argv[1:]]
    out = None
    if "--out" in args:
        i = args.index("--out"); out = pathlib.Path(args[i + 1]); del args[i:i + 2]
    if not args:
        sys.exit(__doc__)
    out = out or pathlib.Path(args[0]).with_suffix("")
    sets = [read(p) for p in args]
    library, route, shared, notes, check, flagged = build(sets)
    out.mkdir(parents=True, exist_ok=True)
    (out / "Starhop Demo.segue.json").write_text(json.dumps(library, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    (out / "route-check.txt").write_text("\n".join(check) + "\n", encoding="utf-8")
    for stale in ("route.txt", "route-FLAGGED.txt"):
        (out / stale).unlink(missing_ok=True)
    (out / ("route-FLAGGED.txt" if flagged else "route.txt")).write_text("|".join(route) + "\n", encoding="utf-8")
    print(f"{sets[0][0]}: {len(library['tracks'])} songs and {len(library['links'])} transitions from {len(sets)} set(s); "
          f"the route has {len(route)} stops, {shared} of its songs also in the crate -> {out}")
    for n in notes:
        print(" - " + n)
    if flagged:
        print("ROUTE FLAGGED, back to research (route-check.txt):")
        for c in check:
            if c.startswith("FLAG"):
                print(" - " + c)
        sys.exit(2)
