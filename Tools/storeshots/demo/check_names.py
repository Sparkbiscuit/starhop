#!/usr/bin/env python3
"""Checks that no demo artist is a real one: asks the public iTunes Search API for each artist name and
prints any exact match (case-insensitive). Only the made-up names in make_demo.py are sent.

Run: python3 Tools/storeshots/demo/check_names.py
"""

import json
import os
import sys
import time
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_demo import SONGS  # noqa: E402


def artists_named(name):
    query = urllib.parse.urlencode({"term": name, "entity": "musicArtist", "limit": 10})
    for attempt in range(5):
        try:
            with urllib.request.urlopen("https://itunes.apple.com/search?" + query, timeout=20) as response:
                results = json.load(response).get("results", [])
            break
        except urllib.error.HTTPError as error:
            if error.code != 429:
                raise
            time.sleep(10 * (attempt + 1))
    else:
        raise RuntimeError("rate limited: " + name)
    return [r["artistName"] for r in results if r.get("artistName", "").lower() == name.lower()]


def main():
    clashes = []
    names = sorted({row[2] for row in SONGS})
    for name in names:
        found = artists_named(name)
        if found:
            clashes.append(name)
        print(("REAL  " if found else "ok    ") + name)
        time.sleep(3)
    print(f"{len(clashes)} of {len(names)} artist names match a real artist: {', '.join(clashes) or 'none'}")
    return 1 if clashes else 0


if __name__ == "__main__":
    sys.exit(main())
