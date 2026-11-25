"""The key reranker's data: feature lines and labels in, 61-number vectors and key indices out.

Feature lines are Tools/analysis-eval's (one JSON object a line); their `keyFeatures` are made by the app's own
Swift code (`StarhopAnalysis.KeyFeatures`), never rebuilt here (docs/plans/analyzer.md, 3.5). A key index is
the template order: 0 to 11 the major keys from C, 12 to 23 the minor keys from C.

Files read here are data, never code: JSON only, opened by path.
"""

import json
import os

import numpy as np

NOTES = {"C": 0, "B#": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "Fb": 4, "E#": 5, "F": 5,
         "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11, "Cb": 11}

# The 61 inputs, in the plan's order: chroma, bass chroma, the 24 template scores, chroma spread, tuning strength.
FEATURE_ORDER = ["chroma", "bassChroma", "templateScores", "chromaSpread", "tuningStrength"]
N_INPUTS = 61

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
# The harness's data/, or another checkout's while its lines aren't merged (ANALYSIS_TRAIN_DATA).
DEFAULT_DATA = os.environ.get("ANALYSIS_TRAIN_DATA") or os.path.join(REPO, "Tools", "analysis-eval", "data")


def key_index(tonic, mode):
    return tonic % 12 + (12 if mode == "minor" else 0)


def parse_key(words):
    """'Eb minor' -> 15. None when it doesn't read (the harness's Camelot.parseKey is the authority)."""
    if not words:
        return None
    parts = words.strip().split()
    if len(parts) != 2 or parts[1] not in ("major", "minor") or parts[0] not in NOTES:
        return None
    return key_index(NOTES[parts[0]], parts[1])


def vector(key_features):
    """The 61 inputs from a line's `keyFeatures`, as float64."""
    out = []
    for name in FEATURE_ORDER:
        v = key_features[name]
        out.extend(v if isinstance(v, list) else [v])
    if len(out) != N_INPUTS:
        raise ValueError(f"keyFeatures has {len(out)} numbers, not {N_INPUTS}")
    return np.asarray(out, dtype=np.float64)


def rotate(x, k):
    """The same music k semitones up: every 12-bin array moves up k bins, each half of the template scores
    too, and tuning strength stays. Works on one vector or a batch (last axis)."""
    x = np.asarray(x)
    k %= 12
    if k == 0:
        return x.copy()
    out = x.copy()
    for start in (0, 12, 24, 36, 48):  # chroma, bass, majors, minors, spread
        out[..., start:start + 12] = np.roll(x[..., start:start + 12], k, axis=-1)
    return out


def rotate_key(index, k):
    return (index % 12 + k) % 12 + (12 if index >= 12 else 0)


def load(set_name, data_dir=DEFAULT_DATA, features_file="features.jsonl", labels_file=None):
    """Every labelled song of a set that has a feature line with keyFeatures and a readable key.

    Returns a list of dicts: id, split, genre, confirmed, truth (key index), x (61 inputs), template (the
    template order, best first), line_key (the key the line reports, which the template order's first should be).
    """
    labels_path = labels_file or os.path.join(data_dir, set_name, "labels.json")
    features_path = os.path.join(data_dir, set_name, features_file)
    if not os.path.exists(labels_path) or not os.path.exists(features_path):
        return []
    with open(labels_path) as f:
        labels = {t["id"]: t for t in json.load(f)["tracks"]}
    songs = []
    with open(features_path) as f:
        for text in f:
            if not text.strip():
                continue
            line = json.loads(text)
            label = labels.get(line["id"])
            if label is None or "keyFeatures" not in line:
                continue
            truth = parse_key(label.get("key"))
            if truth is None:
                continue
            x = vector(line["keyFeatures"])
            template = list(np.argsort(-x[24:48], kind="stable"))
            songs.append({
                "id": line["id"], "split": label["split"], "genre": label.get("genre", ""),
                "confirmed": bool(label.get("keyConfirmed")), "truth": truth, "x": x, "template": template,
                "line_key": key_index(line["key"]["tonic"], line["key"]["mode"]),
            })
    return songs


def mirex(estimate, truth):
    """1 exact, 0.5 a fifth either way (same mode), 0.3 relative, 0.2 parallel, else 0 (analysis-eval's weights)."""
    if estimate == truth:
        return 1.0
    et, em = estimate % 12, estimate >= 12
    tt, tm = truth % 12, truth >= 12
    if em == tm and (et - tt) % 12 in (5, 7):
        return 0.5
    if not tm and em and et == (tt + 9) % 12:  # truth major, answer its relative minor
        return 0.3
    if tm and not em and et == (tt + 3) % 12:  # truth minor, answer its relative major
        return 0.3
    if et == tt and em != tm:
        return 0.2
    return 0.0


def scores(rankings, truths):
    """Exact, top two, top three and MIREX for rankings (best first) against truth indices, with counts."""
    n = len(truths)
    if n == 0:
        return {"n": 0}
    exact = sum(r[0] == t for r, t in zip(rankings, truths))
    top2 = sum(t in r[:2] for r, t in zip(rankings, truths))
    top3 = sum(t in r[:3] for r, t in zip(rankings, truths))
    mx = sum(mirex(r[0], t) for r, t in zip(rankings, truths)) / n
    return {"n": n, "exact": int(exact), "top2": int(top2), "top3": int(top3), "mirex": round(mx, 4)}


def describe(s):
    if not s.get("n"):
        return "no songs"
    n = s["n"]
    return (f"exact {s['exact']}/{n} {100 * s['exact'] / n:.1f}%, top two {s['top2']}/{n} {100 * s['top2'] / n:.1f}%,"
            f" top three {s['top3']}/{n} {100 * s['top3'] / n:.1f}%, MIREX {s['mirex']:.3f}")
