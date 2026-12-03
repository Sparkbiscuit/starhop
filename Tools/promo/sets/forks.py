#!/usr/bin/env python3
"""The story in a famous-set sky (docs/marketing/playbook/skies.md): where the DJ went somewhere else from the same song.

A sky drawn from one set only says "that was the set". Every crate is the same act's other nights, so the sky also
holds the choices: a song played on several nights that led somewhere different each time (a fork), and the moves
made on more than one night (go-to moves). Those go on the first slide, labeled, with the night on each line.

Reads the folder make_set.py wrote (its "Starhop Demo.segue.json": set:0 is the featured night, the rest the crate),
so every title here is the star's name and every ID the song's ID in that sky. Writes into the same folder:
- forks.txt: for reading. Forks first (most different next songs first, then set order), then go-to moves.
- forks.json: the same for the art director's renderer, with song IDs and each night's label.

Run: python3 Tools/promo/sets/forks.py <set folder> [--nights "London,Dublin,Mexico City"]
     (labels in set order, featured night first; default: each set's event as make_set.py named it)
"""
import json
import pathlib
import sys


def main(folder, labels=None):
    lib = json.loads((folder / "Starhop Demo.segue.json").read_text(encoding="utf-8"))
    title = {t["id"]: t["title"] for t in lib["tracks"]}
    artist = {t["id"]: t["artist"] for t in lib["tracks"]}
    sets = sorted(lib["sets"], key=lambda s: int(s["id"].split(":")[1]))
    if labels and len(labels) != len(sets):
        sys.exit(f"--nights has {len(labels)} labels for {len(sets)} sets")
    nights = labels or [s["name"].split(", ")[1] if ", " in s["name"] else s["name"] for s in sets]
    orders = [[it["trackId"] for it in s["items"]] for s in sets]

    # Each night's steps, a song played twice in a row counted once.
    steps = [[(a, b) for a, b in zip(o, o[1:]) if a != b] for o in orders]
    nexts = {}  # song -> night index -> next songs, in order played
    for n, night in enumerate(steps):
        for a, b in night:
            nexts.setdefault(a, {}).setdefault(n, [])
            if b not in nexts[a][n]:
                nexts[a][n].append(b)

    featured = list(dict.fromkeys(orders[0]))
    forks = []
    for pos, song in enumerate(featured):
        per_night = nexts.get(song, {})
        if 0 not in per_night or len(per_night) < 2:
            continue
        distinct = list(dict.fromkeys(b for n in sorted(per_night) for b in per_night[n]))
        if len(distinct) < 2:
            continue
        forks.append({"song": song, "title": title[song], "artist": artist[song], "position": pos,
                      "distinct": len(distinct),
                      "nights": [{"night": nights[n], "next": [{"song": b, "title": title[b]} for b in per_night[n]]}
                                 for n in sorted(per_night)]})
    forks.sort(key=lambda f: (-f["distinct"], f["position"]))

    played = {}
    for n, night in enumerate(steps):
        for step in dict.fromkeys(night):
            played.setdefault(step, []).append(n)
    first_seen = {s: i for i, s in enumerate(dict.fromkeys(s for night in steps for s in night))}
    repeats = [{"from": a, "from_title": title[a], "to": b, "to_title": title[b],
                "nights": [nights[n] for n in ns], "on_featured_night": 0 in ns}
               for (a, b), ns in played.items() if len(ns) >= 2]
    repeats.sort(key=lambda r: (-len(r["nights"]), not r["on_featured_night"], first_seen[(r["from"], r["to"])]))

    out = {"set": sets[0]["name"], "nights": nights, "forks": forks, "repeats": repeats}
    (folder / "forks.json").write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    lines = [sets[0]["name"], "Nights: " + ", ".join(nights), "", f"Forks ({len(forks)}): same song, different next song"]
    for f in forks:
        lines.append(f"  {f['title']} ({f['artist']}), {f['distinct']} different next songs")
        for n in f["nights"]:
            lines.append(f"    {n['night']}: " + ", ".join(x["title"] for x in n["next"]))
    lines += ["", f"Go-to moves ({len(repeats)}): the same transition on more than one night"]
    for r in repeats:
        lines.append(f"  {r['from_title']} -> {r['to_title']}: " + ", ".join(r["nights"]))
    (folder / "forks.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


if __name__ == "__main__":
    args = sys.argv[1:]
    labels = None
    if "--nights" in args:
        i = args.index("--nights"); labels = [x.strip() for x in args[i + 1].split(",")]; del args[i:i + 2]
    if len(args) != 1:
        sys.exit(__doc__)
    main(pathlib.Path(args[0]), labels)
