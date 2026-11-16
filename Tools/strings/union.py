#!/usr/bin/env python3
"""Merges string catalogs by key, for landing parallel branches that each added strings.

    python3 -I Tools/strings/union.py OURS THEIRS [-o OUT] [--base BASE]
    python3 -I Tools/strings/union.py --merge-driver BASE OURS THEIRS

Keys from both sides land in the result. A key both sides have must be identical, or it's a conflict:
the tool lists it and exits 1 without writing (resolve it by hand, or pass --prefer ours|theirs). With a
base (the common ancestor), a key one side deleted and the other left as it was stays deleted. Output is
written as Xcode writes catalogs (two-space indent, " : ", sorted keys), to OUT, or over OURS.

--merge-driver takes git's %O %A %B, so .gitattributes can name it:

    git config merge.xcstrings.driver "python3 -I Tools/strings/union.py --merge-driver %O %A %B"
    echo '*.xcstrings merge=xcstrings' >> .git/info/attributes
"""
import argparse
import json
import sys


def load(path):
    if path is None:
        return None
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write(catalog, path):
    catalog["strings"] = dict(sorted(catalog.get("strings", {}).items()))
    with open(path, "w", encoding="utf-8") as f:
        json.dump(catalog, f, indent=2, separators=(",", " : "), ensure_ascii=False)


def union(ours, theirs, base=None, prefer=None):
    """Returns (merged catalog, conflicting keys)."""
    a, b = ours.get("strings", {}), theirs.get("strings", {})
    o = (base or {}).get("strings", {})
    merged, conflicts = {}, []
    for key in sorted(set(a) | set(b)):
        in_a, in_b = key in a, key in b
        if in_a and in_b:
            if a[key] == b[key]:
                merged[key] = a[key]
            elif key in o and a[key] == o[key]:
                merged[key] = b[key]          # only theirs changed it
            elif key in o and b[key] == o[key]:
                merged[key] = a[key]          # only ours changed it
            elif prefer == "ours":
                merged[key] = a[key]
            elif prefer == "theirs":
                merged[key] = b[key]
            else:
                conflicts.append(key)
        else:
            entry, kept = (a[key], b) if in_a else (b[key], a)
            if key in o and o[key] == entry:
                continue                      # the other side deleted it and this side didn't touch it
            merged[key] = entry
    result = dict(ours)
    result["strings"] = merged
    if ours.get("sourceLanguage") != theirs.get("sourceLanguage"):
        conflicts.append("<sourceLanguage>")
    return result, conflicts


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--merge-driver", nargs=3, metavar=("BASE", "OURS", "THEIRS"))
    parser.add_argument("ours", nargs="?")
    parser.add_argument("theirs", nargs="?")
    parser.add_argument("-o", "--out")
    parser.add_argument("--base")
    parser.add_argument("--prefer", choices=["ours", "theirs"])
    args = parser.parse_args()

    if args.merge_driver:
        base_path, ours_path, theirs_path = args.merge_driver
        out_path = ours_path
    elif args.ours and args.theirs:
        base_path, ours_path, theirs_path = args.base, args.ours, args.theirs
        out_path = args.out or args.ours
    else:
        parser.error("give OURS and THEIRS, or --merge-driver BASE OURS THEIRS")

    merged, conflicts = union(load(ours_path), load(theirs_path), load(base_path), args.prefer)
    if conflicts:
        print(f"{len(conflicts)} key(s) differ on both sides: " + ", ".join(conflicts), file=sys.stderr)
        sys.exit(1)
    write(merged, out_path)
    print(f"{len(merged['strings'])} strings written to {out_path}")


if __name__ == "__main__":
    main()
