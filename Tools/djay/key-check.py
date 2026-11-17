#!/usr/bin/env python3
"""Lists songs from your djay library by djay's key index, beside the key Starhop's provisional table gives
each index, so you can check the table against the key djay itself shows (docs/spec/sources.md, "Key
index"; Packages/StarhopSources/Sources/StarhopSources/Djay/DjayKeyMapping.swift).

    python3 -I Tools/djay/key-check.py [LIBRARY_FOLDER] [--per-index N]

LIBRARY_FOLDER defaults to ~/Music/djay/djay Media Library.djayMediaLibrary. The script never opens djay's
live database: it copies MediaLibrary.db and its -wal and -shm into a new temporary folder, opens the copy
read-only, and deletes the copy when it's done. It writes nothing anywhere else, and prints to this terminal
only (the list holds your song titles, so don't paste it anywhere public).

For each index, find the song in djay, read the key djay shows for it, and compare it with the "Starhop
reads" column. If an index disagrees on every song listed, the table is wrong for that index; if one song
disagrees and the others agree, that's djay's analyzer, not the table.
"""
import os
import shutil
import sqlite3
import sys
import tempfile

DEFAULT_LIBRARY = os.path.expanduser("~/Music/djay/djay Media Library.djayMediaLibrary")
NAMES = ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
MINOR_NAMES = ["Cm", "C#m", "Dm", "Ebm", "Em", "Fm", "F#m", "Gm", "G#m", "Am", "Bbm", "Bm"]


def provisional(index):
    """The provisional table: even 2n is the major n semitones above C; odd is the relative minor."""
    major = index // 2
    if index % 2 == 0:
        tonic, minor = major, False
    else:
        tonic, minor = (major + 9) % 12, True
    relative_major = (tonic + 3) % 12 if minor else tonic
    camelot = ((7 * relative_major) % 12 + 7) % 12 + 1
    name = MINOR_NAMES[tonic] if minor else NAMES[tonic]
    return f"{name} ({camelot}{'A' if minor else 'B'})"


def strings(data):
    """The NUL-terminated strings in a TSAF record, in order, enough to find a title and artist."""
    out, i = [], 0
    while True:
        i = data.find(b"\x08", i)
        if i < 0:
            return out
        j = data.find(b"\x00", i + 1)
        if j < 0:
            return out
        try:
            out.append(data[i + 1:j].decode("utf-8"))
        except UnicodeDecodeError:
            pass
        i = j + 1


def title_and_artist(data):
    found = strings(data)
    try:
        title = found[found.index("title") - 1]
        artist = found[found.index("artist") - 1]
    except (ValueError, IndexError):
        return None
    return title, artist


def main(argv):
    per_index = 2
    args = list(argv)
    if "--per-index" in args:
        at = args.index("--per-index")
        per_index = int(args[at + 1])
        del args[at:at + 2]
    library = args[0] if args else DEFAULT_LIBRARY
    source = os.path.join(library, "MediaLibrary.db")
    if not os.path.exists(source):
        sys.exit(f"No djay library at {library}")

    work = tempfile.mkdtemp(prefix="starhop-djay-keycheck-")
    try:
        for suffix in ("", "-wal", "-shm"):
            if os.path.exists(source + suffix):
                shutil.copy2(source + suffix, os.path.join(work, "MediaLibrary.db" + suffix))
        db = sqlite3.connect("file:" + os.path.join(work, "MediaLibrary.db") + "?mode=ro", uri=True)
        rows = db.execute(
            """SELECT i.keySignatureIndex, i.bpm, t.data
               FROM secondaryIndex_mediaItemAnalyzedDataIndex AS i
               JOIN database2 AS a ON a.rowid = i.rowid AND a.collection = 'mediaItemAnalyzedData'
               JOIN database2 AS t ON t.key = a.key AND t.collection = 'mediaItemTitleIDs'
               ORDER BY i.keySignatureIndex, t.rowid"""
        ).fetchall()
        db.close()
    finally:
        shutil.rmtree(work, ignore_errors=True)

    by_index = {}
    for index, bpm, data in rows:
        names = title_and_artist(data or b"")
        if names is not None and index is not None:
            by_index.setdefault(index, []).append((names, bpm))

    print(f"{'Index':>5}  {'Starhop reads':<14} {'Songs':>5}  Check in djay")
    for index in range(24):
        songs = by_index.get(index, [])
        first = True
        for (title, artist), bpm in songs[:per_index] or [(("(no song with this index)", ""), None)]:
            lead = f"{index:>5}  {provisional(index):<14} {len(songs):>5}" if first else " " * 27
            tempo = f", {bpm:.0f} BPM" if bpm else ""
            print(f"{lead}  {title}{' by ' + artist if artist else ''}{tempo}")
            first = False


if __name__ == "__main__":
    main(sys.argv[1:])
