#!/usr/bin/env python3
"""Checks Starhop's djay key table against keys Starhop estimated itself, with no song names printed.

    python3 -I Tools/djay/key-vote.py [DJAY_LIBRARY_FOLDER] [STARHOP_LIBRARY.sqlite]

For every song that's in both your djay library and Starhop's own database, it sets djay's key index (what the
table maps to a key) beside the key Starhop estimated from the song's preview or file, and prints counts only:
how often the table's key and the estimate agree exactly, are relatives (C and A minor), a fifth apart, and so
on; each index's most common estimate; and how the table ranks among 480 other tables of the same shape (the
twelve key signatures in a different order, majors and minors swapped, other relatives). An estimate is an
analyzer's guess, right about six times in ten, so this can't prove the table: it can show a table is wrong, and
it says which indexes have too few songs to say anything. Only reading djay's own screen settles the rest
(Tools/djay/key-check.py lists songs per index for that).

The defaults are djay's library in ~/Music/djay and the Mac app's Library.sqlite in its container. Neither live
database is opened: both are copied, with their -wal and -shm files, into a new temporary folder, which is
deleted at the end. Nothing is written anywhere else. Songs are joined by Apple Music catalog ID, then by
title and artist, and none is named in the output (your library is yours).
"""
import collections
import os
import re
import shutil
import sqlite3
import sys
import tempfile
import unicodedata
import json

DJAY = os.path.expanduser("~/Music/djay/djay Media Library.djayMediaLibrary")
APP = os.path.expanduser(
    "~/Library/Containers/com.christoforakis.starhop/Data/Library/Application Support/Starhop/Library.sqlite"
)
NAMES = ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]


def copy_db(source, folder, name):
    """Copies a SQLite file with its -wal and -shm into `folder` and opens the copy read-only."""
    target = os.path.join(folder, name)
    shutil.copy2(source, target)
    for suffix in ("-wal", "-shm"):
        if os.path.exists(source + suffix):
            shutil.copy2(source + suffix, target + suffix)
    return sqlite3.connect("file:" + target + "?mode=ro", uri=True)


def strings(data):
    return [m.decode("utf8", "ignore") for m in re.findall(rb"\x08([^\x00]{1,300})\x00", data)]


def norm(text):
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()
    text = re.sub(r"\(.*?\)|\[.*?\]|feat\..*", "", text)
    return re.sub(r"[^a-z0-9]", "", text)


def provisional(index):
    """The table in DjayKeyMapping.swift: an even index is a major key, an odd one its relative minor."""
    major = index // 2
    return (major, "major") if index % 2 == 0 else ((major + 9) % 12, "minor")


def relation(a, b):
    if a == b:
        return "exact"
    (ta, ma), (tb, mb) = a, b
    if ma != mb:
        major, minor = (ta, tb) if ma == "major" else (tb, ta)
        if (minor + 3) % 12 == major:
            return "relative"
        return "parallel" if ta == tb else "other"
    return "fifth" if (ta - tb) % 12 in (5, 7) else ("semitone" if (ta - tb) % 12 in (1, 11) else "other")


def label(key):
    return NAMES[key[0]] + ("m" if key[1] == "minor" else "")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    library = args[0] if args else DJAY
    app_db = args[1] if len(args) > 1 else APP
    folder = tempfile.mkdtemp(prefix="starhop-key-vote-")
    try:
        dj = copy_db(os.path.join(library, "MediaLibrary.db"), folder, "MediaLibrary.db")
        app = copy_db(app_db, folder, "Library.sqlite")
        index_of = {}
        for key, index in dj.execute(
            "SELECT d.key, i.keySignatureIndex FROM database2 d JOIN secondaryIndex_mediaItemAnalyzedDataIndex i "
            "ON i.rowid = d.rowid WHERE d.collection = 'mediaItemAnalyzedData'"
        ):
            index_of[key] = index
        catalog, names = {}, {}
        for key, data in dj.execute("SELECT key, data FROM database2 WHERE collection = 'globalMediaItemLocations'"):
            parts = strings(data)
            if "title" in parts and "artist" in parts:
                names[key] = (parts[parts.index("title") - 1], parts[parts.index("artist") - 1])
            for part in parts:
                match = re.match(r"apple-music:catalog:track:(\d+)", part)
                if match:
                    catalog[key] = match.group(1)

        estimates, by_title = {}, {}
        for song_id, title, artist, key_json, deleted in app.execute("SELECT id, title, artist, key, deletedAt FROM song"):
            if deleted or not key_json:
                continue
            value = json.loads(key_json)
            estimates[song_id] = (value["value"]["tonic"], value["value"]["mode"])
            by_title.setdefault(norm(title), []).append((song_id, norm(artist)[:6]))

        rows = []
        for key, index in index_of.items():
            song_id = "am:" + catalog[key] if key in catalog else None
            if song_id not in estimates and key in names:
                title, artist = names[key]
                found = [s for s, a in by_title.get(norm(title), []) if a == norm(artist)[:6]]
                song_id = found[0] if len(found) == 1 else None
            if song_id in estimates:
                rows.append((index, estimates[song_id]))
        print("songs in djay's library:", len(index_of), "| also with a Starhop key estimate:", len(rows))
        if not rows:
            return
        print("the table against the estimates:", dict(collections.Counter(relation(provisional(i), k) for i, k in rows)))

        print("\nindex  songs  table says  most common estimates")
        by_index = collections.defaultdict(list)
        for index, key in rows:
            by_index[index].append(key)
        for index in range(24):
            counts = collections.Counter(label(k) for k in by_index[index]).most_common(3)
            print("%5d  %5d  %-10s  %s" % (index, len(by_index[index]), label(provisional(index)), counts))

        # 480 tables of the same shape: positions in steps of a semitone, a fifth, ..., a start, which of each
        # pair is major, and the minor's tonic relative to the major's.
        scores = []
        for step in (1, 5, 7, 11):
            for start in range(12):
                for major_first in (0, 1):
                    for offset in (9, 0, 5, 7, 3):
                        def table(i):
                            tonic = (step * (i // 2) + start) % 12
                            return (tonic, "major") if i % 2 == major_first else ((tonic + offset) % 12, "minor")
                        exact = sum(1 for i, k in rows if table(i) == k)
                        scores.append((exact, (step, start, major_first, offset)))
        scores.sort(reverse=True)
        mine = [s for s in scores if s[1] == (1, 0, 0, 9)][0][0]
        print("\nof 480 tables of the same shape, the best answer %d of %d exactly; the table in the app, %d." % (
            scores[0][0], len(rows), mine))
        runner_up = max(s[0] for s in scores if s[1] != (1, 0, 0, 9))
        print("the best of the others: %d." % runner_up)
    finally:
        shutil.rmtree(folder, ignore_errors=True)


if __name__ == "__main__":
    main()
