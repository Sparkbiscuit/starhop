#!/usr/bin/env python3
"""The demo library: believable fictional songs for the store screenshots, the App Preview and onboarding's
sample sky (docs/marketing/store/visual-system.md, The demo library; docs/design/onboarding.md, The sky).

Every artist and title here is made up, and none is a real artist (checked against the iTunes Search API on 2026-11-28 by
`check_names.py`). Nick's own library is personal and is never used for anything public.

Writes, next to this script:
- `Starhop Demo.segue.json`: the whole library (44 songs, transitions, a set, two ideas), a web backup
  (version 1) that `-StarhopImport` or the `-StarhopDemoStore YES` loader brings in.
- `covers.json`: each song's slug, words and cover style, for `make_covers.swift`.
- `onboarding-sample.segue.json`: the first 18 songs and the transitions among them, for
  App/Resources/Onboarding/sample.segue.json.

BPM, key and energy come as preview estimates (the web's `analysis`), as a library's would after Starhop
read each preview. There are no preview URLs and no Apple IDs, so nothing plays or matches; artwork is the
cover art in covers/, named by song slug (`make_covers.py`).

Run: python3 Tools/storeshots/demo/make_demo.py
"""

import json
import os
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))

# Camelot to pitch class: A is minor, B is major.
CAMELOT_A = {1: 8, 2: 3, 3: 10, 4: 5, 5: 0, 6: 7, 7: 2, 8: 9, 9: 4, 10: 11, 11: 6, 12: 1}
CAMELOT_B = {1: 11, 2: 6, 3: 1, 4: 8, 5: 3, 6: 10, 7: 5, 8: 0, 9: 7, 10: 2, 11: 9, 12: 4}

# slug, title, artist, camelot, bpm, energy, seconds, genre, year, cover style
SONGS = [
    # The onboarding sample: the first 18.
    ("tidewater", "Tidewater", "Juno Ardell", "8A", 124, 6, 382, "House", 2025, "tide"),
    ("glasshouse", "Glasshouse", "Mara Lindqvoss", "9A", 124, 6, 401, "House", 2026, "grid"),
    ("low-orbit", "Low Orbit", "Halcyon Tramway", "10A", 125, 7, 365, "Melodic House", 2025, "orbit"),
    ("last-tram-home", "Last Tram Home", "Neon Vestry", "11A", 126, 7, 348, "House", 2026, "type"),
    ("velvet-static", "Velvet Static", "Ines Ofori-Lahn", "12A", 127, 8, 392, "Tech House", 2026, "bars"),
    ("dovetail", "Dovetail", "Sami Adeyolu", "12B", 128, 8, 337, "House", 2025, "fold"),
    ("saltwater-radio", "Saltwater Radio", "Wren & Hollisby", "1B", 126, 7, 304, "Nu Disco", 2024, "type"),
    ("copper-sun", "Copper Sun", "Kito Amarelo", "7A", 123, 5, 421, "Afro House", 2026, "sun"),
    ("undertow", "Undertow", "Kassia Molnar", "6A", 122, 5, 389, "Deep House", 2025, "tide"),
    ("morning-platform", "Morning Platform", "Tomas Wildbrook", "5A", 121, 4, 356, "Deep House", 2024, "grid"),
    ("paper-lanterns", "Paper Lanterns", "Elodie Fenwright", "8B", 122, 5, 214, "Pop", 2026, "dots"),
    ("night-ferry", "Night Ferry", "Oskar Brandvold", "9B", 124, 6, 377, "House", 2025, "orbit"),
    ("ferris-wheel", "Ferris Wheel", "Dario Mendelo", "10B", 125, 7, 331, "House", 2026, "wheel"),
    ("satellite-hearts", "Satellite Hearts", "Lila Corvane", "11B", 126, 7, 198, "Pop", 2026, "dots"),
    ("blue-hour-drive", "Blue Hour Drive", "Celeste Ardoyne", "2A", 124, 6, 360, "Melodic House", 2025, "sun"),
    ("firelight", "Firelight", "Arlo Pennick", "3A", 125, 7, 344, "House", 2026, "bars"),
    ("kopf-hoch-kiez", "Kopf hoch, Kiez", "Bolle & Matz", "4A", 100, 8, 176, "Deutschrap", 2026, "type"),
    ("zehn-nach-zwei", "Zehn nach Zwei", "Lenny Kranzberg", "5A", 102, 7, 189, "Deutschrap", 2025, "type"),
    # The rest of the library.
    ("treppenhaus", "Treppenhaus", "Kaya Brix", "6A", 98, 8, 168, "Deutschrap", 2026, "grid"),
    ("bis-die-sonne-kommt", "Bis die Sonne kommt", "Juri Falk & DJ Molle", "7A", 104, 9, 201, "Deutschrap", 2026, "sun"),
    ("spaetkauf-romantik", "Spätkauf Romantik", "Nele Sander", "8A", 96, 6, 183, "Deutschrap", 2025, "dots"),
    ("gold-on-your-collar", "Gold on Your Collar", "Romy Hale", "9B", 118, 6, 207, "Pop", 2026, "fold"),
    ("parking-lot-prom", "Parking Lot Prom", "The Lemon Coast", "10B", 120, 7, 222, "Pop", 2025, "wheel"),
    ("say-it-slower", "Say It Slower", "Ava Merriden", "4B", 120, 5, 236, "Pop", 2026, "type"),
    ("cherry-lights", "Cherry Lights", "Pia Novak", "5B", 124, 7, 201, "Dance Pop", 2026, "dots"),
    ("holiday-mode", "Holiday Mode", "Max Beauclair", "6B", 126, 8, 189, "Dance Pop", 2025, "sun"),
    ("iron-bloom", "Iron Bloom", "Vossgarde", "1A", 128, 8, 412, "Techno", 2026, "bars"),
    ("overpass", "Overpass", "Hana Kurose", "2A", 129, 8, 398, "Tech House", 2025, "grid"),
    ("signal-fire", "Signal Fire", "Rook & Lantern", "3A", 130, 9, 371, "Tech House", 2026, "orbit"),
    ("strobe-garden", "Strobe Garden", "Mika Satoyama", "4A", 128, 9, 405, "Techno", 2026, "bars"),
    ("lemonade-lido", "Lemonade Lido", "Pablo Serrat", "7B", 115, 4, 312, "Nu Disco", 2025, "sun"),
    ("sundial", "Sundial", "Etta Moreau", "8B", 116, 4, 334, "Nu Disco", 2026, "wheel"),
    ("slow-motion-summer", "Slow Motion Summer", "Cass Delgado", "9B", 114, 5, 288, "Nu Disco", 2024, "tide"),
    ("room-tone", "Room Tone", "Felix Amsel", "6A", 118, 4, 446, "Deep House", 2025, "grid"),
    ("golden-mile", "Golden Mile", "The Marlowe Club", "7B", 120, 6, 319, "Disco House", 2026, "fold"),
    ("mare-alta", "Maré Alta", "Lua Batista", "9A", 122, 6, 397, "Afro House", 2026, "tide"),
    ("kalimba-rain", "Kalimba Rain", "Tunde Akin", "10A", 123, 6, 415, "Afro House", 2025, "dots"),
    ("calor-de-abril", "Calor de Abril", "Rafa Ortezuela", "11A", 124, 7, 362, "Latin House", 2026, "sun"),
    ("long-way-back", "Long Way Back", "The Pinehollow", "1B", 122, 5, 341, "Melodic House", 2024, "orbit"),
    ("everything-after", "Everything After", "June Callowell", "12B", 120, 5, 296, "Pop", 2025, "type"),
    ("arrivals-hall", "Arrivals Hall", "Oren Vey", "2B", 124, 6, 353, "House", 2026, "grid"),
    ("northern-line", "Northern Line", "Smilla Berg", "3B", 126, 7, 337, "House", 2025, "wheel"),
    ("weekender", "Weekender", "Nico Valentrei", "11B", 128, 8, 214, "Dance Pop", 2026, "bars"),
    ("afterparty-rules", "Afterparty Rules", "Joni Kessler", "12A", 127, 8, 368, "Tech House", 2026, "fold"),
]

SAMPLE = 18

# from, to, status, rating, technique, notes, (out, in) cue seconds or None
LINKS = [
    # Among the sample. The route Tidewater, Glasshouse, Low Orbit, Last Tram Home, Velvet Static is the
    # best path from Tidewater to Velvet Static (onboarding page 2).
    ("tidewater", "glasshouse", "played", 4, "blend", "Long blend, 32 bars. Bass swap on the drop.", (322, 0)),
    ("glasshouse", "low-orbit", "played", 5, "blend", "Pads sit together. Ride it out of the break.", (341, 16)),
    ("low-orbit", "last-tram-home", "tested", 3, "filter", "Low cut on Low Orbit as the vocal comes in.", None),
    ("last-tram-home", "velvet-static", "played", 4, "drop", None, (300, 31)),
    ("tidewater", "paper-lanterns", "idea", 0, None, "Try the acapella over the outro.", None),
    ("paper-lanterns", "night-ferry", "played", 3, "echo", None, None),
    ("night-ferry", "ferris-wheel", "played", 4, "blend", None, (318, 0)),
    ("ferris-wheel", "satellite-hearts", "tested", 3, "cut", "Cut on the one, chorus first.", None),
    ("satellite-hearts", "dovetail", "played", 4, "blend", None, None),
    ("velvet-static", "dovetail", "played", 5, "blend", "Same groove. Swap the hats first.", (338, 8)),
    ("copper-sun", "tidewater", "played", 4, "blend", None, (360, 0)),
    ("undertow", "copper-sun", "tested", 3, "loop", "Loop the last 8 of Undertow.", None),
    ("morning-platform", "undertow", "played", 4, "blend", None, None),
    ("zehn-nach-zwei", "morning-platform", "played", 3, "cut", "Hard cut after the hook. Big tempo jump, let it breathe.", None),
    ("kopf-hoch-kiez", "zehn-nach-zwei", "played", 5, "cut", "Crowd shouts the hook. Cut on the last word.", None),
    ("saltwater-radio", "blue-hour-drive", "idea", 0, None, None, None),
    ("blue-hour-drive", "firelight", "played", 4, "blend", None, (300, 0)),
    ("firelight", "kopf-hoch-kiez", "played", 3, "spinback", "Spinback, then straight in.", None),
    ("dovetail", "saltwater-radio", "played", 4, "blend", None, None),
    ("glasshouse", "night-ferry", "tested", 4, "blend", None, None),
    # The rest.
    ("lemonade-lido", "sundial", "played", 4, "blend", "Warm-up opener pair.", None),
    ("sundial", "paper-lanterns", "played", 4, "blend", None, None),
    ("night-ferry", "glasshouse", "played", 4, "blend", None, None),
    ("dovetail", "iron-bloom", "tested", 3, "drop", "Energy jump. Wait for the breakdown.", None),
    ("iron-bloom", "overpass", "played", 4, "blend", None, None),
    ("overpass", "signal-fire", "played", 5, "blend", None, (360, 32)),
    ("signal-fire", "strobe-garden", "played", 5, "blend", "Peak. Let both kicks run for 16.", None),
    ("strobe-garden", "kopf-hoch-kiez", "tested", 3, "cut", None, None),
    ("kopf-hoch-kiez", "treppenhaus", "played", 4, "cut", None, None),
    ("treppenhaus", "bis-die-sonne-kommt", "played", 5, "cut", "Everyone knows this one.", None),
    ("bis-die-sonne-kommt", "spaetkauf-romantik", "tested", 3, "echo", None, None),
    ("spaetkauf-romantik", "zehn-nach-zwei", "played", 4, "cut", None, None),
    ("gold-on-your-collar", "parking-lot-prom", "played", 4, "blend", None, None),
    ("parking-lot-prom", "satellite-hearts", "played", 4, "blend", None, None),
    ("say-it-slower", "cherry-lights", "tested", 3, "echo", "Echo out the last line.", None),
    ("cherry-lights", "holiday-mode", "played", 5, "blend", None, None),
    ("holiday-mode", "weekender", "played", 4, "blend", None, None),
    ("weekender", "afterparty-rules", "played", 4, "drop", None, None),
    ("afterparty-rules", "velvet-static", "tested", 4, "blend", None, None),
    ("slow-motion-summer", "gold-on-your-collar", "played", 3, "blend", None, None),
    ("room-tone", "golden-mile", "played", 4, "blend", None, None),
    ("golden-mile", "lemonade-lido", "tested", 3, "blend", None, None),
    ("golden-mile", "sundial", "played", 4, "blend", None, None),
    ("mare-alta", "kalimba-rain", "played", 5, "blend", "Percussion locks. Twelve bars of both.", None),
    ("kalimba-rain", "calor-de-abril", "played", 4, "blend", None, None),
    ("calor-de-abril", "last-tram-home", "tested", 3, "filter", None, None),
    ("copper-sun", "mare-alta", "idea", 0, None, None, None),
    ("long-way-back", "everything-after", "played", 4, "blend", "Closer pair.", None),
    ("saltwater-radio", "long-way-back", "played", 3, "blend", None, None),
    ("arrivals-hall", "northern-line", "played", 4, "blend", None, None),
    ("blue-hour-drive", "arrivals-hall", "tested", 3, "blend", None, None),
    ("northern-line", "firelight", "played", 4, "blend", None, None),
]

MASHUPS = [("say-it-slower", "room-tone", "Acapella over the Room Tone groove.")]

SET = {
    "name": "Friday at Kiln",
    "date": "2026-12-04",
    "notes": "Warm-up into peak. Doors at 10.",
    "songs": [
        "lemonade-lido", "sundial", "paper-lanterns", "night-ferry", "glasshouse", "low-orbit",
        "last-tram-home", "velvet-static", "dovetail", "iron-bloom", "signal-fire", "strobe-garden",
    ],
}

IDEAS = [
    ("Ask Juno Ardell about a Tidewater dub", "note"),
    ("Bolle & Matz", "artist"),
]


def key(camelot):
    number, letter = int(camelot[:-1]), camelot[-1]
    if letter == "A":
        return {"tonic": CAMELOT_A[number], "mode": "minor"}
    return {"tonic": CAMELOT_B[number], "mode": "major"}


def millis(day, hour=20):
    return int(datetime(2026, 10, 1, hour, tzinfo=timezone.utc).timestamp() * 1000) + day * 86_400_000


def track(index, row):
    slug, title, artist, camelot, bpm, energy, seconds, genre, year, _style = row
    added = millis(index % 50, 18 + index % 5)
    return {
        "id": "demo:" + slug,
        "title": title,
        "artist": artist,
        "album": title if index % 3 else title + " EP",
        "durationMs": seconds * 1000,
        "genre": genre,
        "releaseDate": f"{year}-0{1 + index % 9}-1{index % 9}",
        "analysis": {
            "version": 1,
            "duration": 30,
            "bpm": float(bpm),
            "bpmConfidence": round(0.86 + (index % 7) * 0.02, 2),
            "key": key(camelot),
            "keyConfidence": round(0.78 + (index % 5) * 0.04, 2),
            "energy": float(energy),
        },
        "tags": [],
        "origin": {"kind": "manual"},
        "addedAt": added,
        "updatedAt": added,
    }


def link(index, row, kind="transition"):
    source, target, status, rating, technique, notes, cues = row
    made = millis(20 + index % 30, 23)
    out = {
        "id": f"ln:demo{index}",
        "from": "demo:" + source,
        "to": "demo:" + target,
        "kind": kind,
        "rating": rating,
        "status": status,
        "createdAt": made,
        "updatedAt": made,
    }
    if technique:
        out["technique"] = technique
    if notes:
        out["notes"] = notes
    if cues:
        out["outAt"], out["inAt"] = cues
    return out


def bundle(songs, links, sets, ideas):
    return {
        "app": "segue",
        "version": 1,
        "exportedAt": "2026-11-28T12:00:00.000Z",
        "tracks": songs,
        "links": links,
        "sets": sets,
        "ideas": ideas,
    }


def main():
    slugs = [row[0] for row in SONGS]
    assert len(set(slugs)) == len(slugs), "slugs repeat"
    known = set(slugs)
    for row in LINKS + [(a, b, "", 0, None, None, None) for a, b, _ in MASHUPS]:
        assert row[0] in known and row[1] in known, row
    assert all(s in known for s in SET["songs"])

    tracks = [track(i, row) for i, row in enumerate(SONGS)]
    links = [link(i, row) for i, row in enumerate(LINKS)]
    links += [
        link(len(LINKS) + i, (a, b, "tested", 4, "acapella", note, None), kind="mashup")
        for i, (a, b, note) in enumerate(MASHUPS)
    ]
    made = millis(40)
    sets = [{
        "id": "set:demo-kiln",
        "name": SET["name"],
        "date": SET["date"],
        "notes": SET["notes"],
        "items": [{"id": f"item:demo{i}", "trackId": "demo:" + s} for i, s in enumerate(SET["songs"])],
        "createdAt": made,
        "updatedAt": made,
    }]
    ideas = [
        {"id": f"idea:demo{i}", "text": text, "kind": kind, "createdAt": made}
        for i, (text, kind) in enumerate(IDEAS)
    ]

    def write(name, data):
        with open(os.path.join(HERE, name), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
            f.write("\n")

    write("Starhop Demo.segue.json", bundle(tracks, links, sets, ideas))

    sample_ids = {"demo:" + s for s in slugs[:SAMPLE]}
    sample_links = [l for l in links if l["from"] in sample_ids and l["to"] in sample_ids]
    write("onboarding-sample.segue.json", bundle(tracks[:SAMPLE], sample_links, [], []))
    covers = [
        {"slug": r[0], "title": r[1], "artist": r[2], "camelot": r[3], "genre": r[7], "year": r[8], "style": r[9]}
        for r in SONGS
    ]
    write("covers.json", covers)
    print(f"{len(tracks)} songs, {len(links)} transitions; sample {SAMPLE} songs, {len(sample_links)} transitions")


if __name__ == "__main__":
    main()
