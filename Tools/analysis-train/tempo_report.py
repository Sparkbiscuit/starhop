"""Tempo errors on cached feature lines, by kind, with the measures behind each kind.

    python3 -I Tools/analysis-train/tempo_report.py LABELS FEATURES [--gate 0.40] [--songs]

Reads a set's labels.json and its feature lines (Tools/analysis-eval's format) and prints, per split, how
many counted tempos are correct (within 2%) or each kind of error: a simple ratio within 4% of it (x2, x1/2,
x3/2, x2/3, x4/3, x3/4) or `other`. Beside each kind, the median bpmConfidence and pulseClarity, which is
what a gate or the octave model can use, and where the truth sits among the three candidates (second, third),
which is all a tempo candidate reranker could reach. --gate shows what a preview confidence floor keeps and withholds
(the app's floor is Analyzer.minPreviewTempoConfidence; the harness's stored-tempo table is the record).
Standard library only, so it runs without the training environment. Labels and lines are data, never code.
"""

import argparse
import json
import statistics
import sys

KINDS = [("x2", 2.0), ("x1/2", 0.5), ("x3/2", 1.5), ("x2/3", 2 / 3), ("x4/3", 4 / 3), ("x3/4", 0.75)]
ORDER = ["correct"] + [k for k, _ in KINDS] + ["other", "none"]


def kind(detected, truth):
    """The tempo error kind, as analysis-eval names them; `none` when no tempo was read."""
    if detected <= 0:
        return "none"
    r = detected / truth
    if abs(r - 1) <= 0.02:
        return "correct"
    for name, m in KINDS:
        if abs(r / m - 1) <= 0.04:
            return name
    return "other"


def folded_ok(detected, truth):
    return detected > 0 and any(abs(detected * m / truth - 1) <= 0.02 for m in (1, 2, 0.5))


def rows(labels_path, features_path):
    with open(labels_path) as f:
        labels = {t["id"]: t for t in json.load(f)["tracks"]}
    out = []
    with open(features_path) as f:
        for text in f:
            if not text.strip():
                continue
            line = json.loads(text)
            t = labels.get(line["id"])
            if not t or t.get("bpm") is None or t.get("bpmDisputed"):
                continue
            m = line.get("measures", {})
            out.append({
                "id": line["id"], "split": t["split"], "title": t.get("title", ""), "truth": float(t["bpm"]),
                "bpm": float(line["bpm"]), "confidence": float(line["bpmConfidence"]),
                "pulse": float(m.get("pulseClarity", 0)), "kind": kind(float(line["bpm"]), float(t["bpm"])),
                "folded": folded_ok(float(line["bpm"]), float(t["bpm"])),
                "candidates": [c["bpm"] for c in line.get("bpmCandidates", [])],
            })
    return out


def place(candidates, truth):
    """1, 2 or 3 for the candidate within 2% of the truth, else 0."""
    for i, c in enumerate(candidates[:3]):
        if abs(c / truth - 1) <= 0.02:
            return i + 1
    return 0


def median(xs):
    return f"{statistics.median(xs):.2f}" if xs else "-"


def report(all_rows, gate):
    splits = ["tuning", "heldout"] + sorted({r["split"] for r in all_rows} - {"tuning", "heldout"})
    for split in splits:
        group = [r for r in all_rows if r["split"] == split]
        if not group:
            continue
        print(f"{split}: {len(group)} counted tempos")
        print(f"  {'kind':8} {'count':>12} {'confidence':>11} {'pulse':>6} {'2nd':>4} {'3rd':>4}")
        for k in ORDER:
            g = [r for r in group if r["kind"] == k]
            if not g:
                continue
            share = f"{len(g)}/{len(group)} {100 * len(g) / len(group):4.1f}%"
            places = [place(r["candidates"], r["truth"]) for r in g]
            print(f"  {k:8} {share:>12} {median([r['confidence'] for r in g]):>11} {median([r['pulse'] for r in g]):>6}"
                  f" {places.count(2):>4} {places.count(3):>4}")
        if gate is not None:
            kept = [r for r in group if r["bpm"] > 0 and r["confidence"] >= gate]
            held = [r for r in group if not (r["bpm"] > 0 and r["confidence"] >= gate)]
            print(f"  gate {gate:.2f}: kept {len(kept)}, of which not even folded {sum(not r['folded'] for r in kept)};"
                  f" withheld {len(held)}: not even folded {sum(not r['folded'] for r in held)},"
                  f" octave {sum(r['folded'] and r['kind'] != 'correct' for r in held)},"
                  f" correct {sum(r['kind'] == 'correct' for r in held)}")


def main(argv):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("labels")
    p.add_argument("features")
    p.add_argument("--gate", type=float, default=None, help="a preview confidence floor to try")
    p.add_argument("--songs", action="store_true", help="list every tempo that isn't correct")
    a = p.parse_args(argv)
    all_rows = rows(a.labels, a.features)
    report(all_rows, a.gate)
    if a.songs:
        for r in sorted(all_rows, key=lambda r: (r["split"], r["kind"], r["confidence"])):
            if r["kind"] != "correct":
                print(f"{r['split']:8} {r['kind']:7} truth {r['truth']:6.1f} read {r['bpm']:6.1f} x{r['bpm'] / r['truth']:.3f}"
                      f" conf {r['confidence']:.2f} pulse {r['pulse']:.2f} candidates {r['candidates']} {r['title'][:40]}")


if __name__ == "__main__":
    main(sys.argv[1:])
