#!/usr/bin/env python3
"""Checks App/Resources/Localizable.xcstrings against Nick's copy rules (HANDOFF.md, Words).

    python3 -I Tools/strings/check.py [CATALOG]

Every entry is either a draft (its comment starts with "DRAFT:" and every string unit is needs_review)
or listed in Tools/strings/approved.txt (one key per line, # comments) once Nick has approved it. No value
anywhere, variations and substitutions included, may hold an em or en dash. Exits 1 and lists every
problem when anything fails.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_CATALOG = os.path.join(ROOT, "App", "Resources", "Localizable.xcstrings")
APPROVED = os.path.join(os.path.dirname(os.path.abspath(__file__)), "approved.txt")
DASHES = {"—": "em dash", "–": "en dash"}


def approved_keys():
    if not os.path.exists(APPROVED):
        return set()
    with open(APPROVED, encoding="utf-8") as f:
        return {line.strip() for line in f if line.strip() and not line.lstrip().startswith("#")}


def string_units(node, path=()):
    """Every stringUnit under a localization, with where it sits."""
    if isinstance(node, dict):
        if "stringUnit" in node and isinstance(node["stringUnit"], dict):
            yield path, node["stringUnit"]
        for key, value in node.items():
            if key != "stringUnit":
                yield from string_units(value, path + (key,))
    elif isinstance(node, list):
        for index, value in enumerate(node):
            yield from string_units(value, path + (str(index),))


def check(catalog_path):
    with open(catalog_path, encoding="utf-8") as f:
        catalog = json.load(f)
    approved = approved_keys()
    problems = []
    strings = catalog.get("strings", {})
    for key, entry in sorted(strings.items()):
        localizations = entry.get("localizations", {})
        units = list(string_units(localizations))
        if not units:
            problems.append(f"{key}: no localized value")
        for path, unit in units:
            where = "/".join(path)
            value = unit.get("value", "")
            for dash, name in DASHES.items():
                if dash in value:
                    problems.append(f"{key} [{where}]: {name} in {value!r}")
            if key not in approved and unit.get("state") != "needs_review":
                problems.append(f"{key} [{where}]: state is {unit.get('state')!r}, not needs_review")
        if key not in approved and not entry.get("comment", "").startswith("DRAFT:"):
            problems.append(f"{key}: comment doesn't start with 'DRAFT:'")
    for key in sorted(approved - set(strings)):
        problems.append(f"approved.txt lists {key}, which isn't in the catalog")
    return len(strings), problems


def main():
    catalog_path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_CATALOG
    count, problems = check(catalog_path)
    if problems:
        print(f"{len(problems)} problem(s) in {os.path.relpath(catalog_path, ROOT)}:")
        for problem in problems:
            print("  " + problem)
        sys.exit(1)
    print(f"{count} strings: every one a DRAFT needing review or approved, and no em or en dashes.")


if __name__ == "__main__":
    main()
