#!/usr/bin/env python3
"""Daily App Store rank check for Starhop (operations.md, Scheduled tasks: Rank check).

Asks Apple's public iTunes Search API (US store, iPhone apps, no account) where Starhop places for each
search term, and appends one row per term to docs/marketing/ranks.csv: date, term, rank (blank when
Starhop isn't in the first 50), and the top result. The API is a close stand-in for App Store search,
not the same ranking, so read trends, not single days.

Usage: python3 Tools/marketing/rankcheck.py [--print]
Set RANKS_OUT to write somewhere else (the daily scheduled task writes build/marketing/ranks.csv, which git
ignores, so the main checkout stays clean; copy rows into docs/marketing/ranks.csv for the Monday note).
"""
import csv
import datetime
import json
import os
import pathlib
import sys
import time
import urllib.parse
import urllib.request

APP_ID = 6835251078
TERMS = [
    "starhop", "dj set planner", "dj transition map", "dj transitions", "dj planner", "set planner",
    "harmonic mixing", "dj notes", "setlist", "tracklist", "key finder", "bpm key", "dj requests",
    "camelot wheel", "transition map",
]
OUT = pathlib.Path(os.environ.get("RANKS_OUT") or pathlib.Path(__file__).resolve().parents[2] / "docs" / "marketing" / "ranks.csv")


def rank(term):
    q = urllib.parse.urlencode({"term": term, "entity": "software", "country": "us", "limit": 50})
    req = urllib.request.Request(f"https://itunes.apple.com/search?{q}", headers={"User-Agent": "rank-check/1.0"})
    with urllib.request.urlopen(req, timeout=20) as r:
        results = json.load(r)["results"]
    ids = [x.get("trackId") for x in results]
    top = results[0]["trackName"] if results else ""
    return (ids.index(APP_ID) + 1 if APP_ID in ids else None), top


def main():
    today = datetime.date.today().isoformat()
    rows = []
    for term in TERMS:
        try:
            pos, top = rank(term)
        except Exception as e:  # one bad term shouldn't lose the rest
            pos, top = None, f"error: {e}"
        rows.append([today, term, "" if pos is None else pos, top])
        time.sleep(1)  # Apple rate-limits this API at roughly 20 calls a minute
    OUT.parent.mkdir(parents=True, exist_ok=True)
    new = not OUT.exists()
    with OUT.open("a", newline="") as f:
        w = csv.writer(f)
        if new:
            w.writerow(["date", "term", "rank", "top_result"])
        w.writerows(rows)
    if "--print" in sys.argv:
        for _, term, pos, top in rows:
            print(f"{term:20} {str(pos or '-'):>3}  {top}")


if __name__ == "__main__":
    main()
