"""Trains the octave model (docs/plans/analyzer.md, 3.5) and prints its tuning scores against the off-beat rule.

    build/analysis-train-venv/bin/python -I Tools/analysis-train/train_octave.py [--data DIR] [--heldout]

- Logistic regression over what the tempo code already measures, as the feature line has it: doubleRatio,
  offbeatRatio, lowOffbeatRatio, kickConcentration, pulseClarity, onsetRate, fluxMean, brightness, and the
  tempo read. One output: the probability that the other octave is right.
- The decision it makes is the off-beat rule's: whether a slow reading (78 to 95, whose double is 156 to 190)
  should be doubled, or a fast one (156 to 190) halved. Only those readings are open; anywhere else the tempo
  range settles the octave. The feature line's measures are taken at the tempo read, so the model corrects
  the rule's choice rather than replacing the rule (MODEL.md says why, and what step 8 would change).
- Trains on synthetic loops only (synth_octave.py): GiantSteps and previews-71 are evaluation only, and
  fma-keys has no tempo labels. Scores on previews-71 tuning and GiantSteps' first 30 seconds, tuning.
- Writes TempoOctave.mlmodel, its 100 reference examples and octave-scores.json under --out.
"""

import argparse
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coreml  # noqa: E402
import keydata  # noqa: E402
from train_key import analyzer_version  # noqa: E402

SEED = 2026
MEASURES = ["doubleRatio", "offbeatRatio", "lowOffbeatRatio", "kickConcentration", "pulseClarity", "onsetRate",
            "fluxMean", "brightness"]
INPUTS = MEASURES + ["bpm"]
SLOW = (78.0, 95.0)  # doubling lands at 156 to 190
FAST = (156.0, 190.0)  # Params.fastMaxBPM is 190
OUT = os.path.join(keydata.REPO, "build", "analysis-train")


def other_octave(bpm):
    return bpm / 2 if bpm >= FAST[0] else bpm * 2


def is_open(bpm):
    return SLOW[0] <= bpm <= SLOW[1] or FAST[0] <= bpm <= FAST[1]


def close(a, b):
    return b > 0 and abs(a / b - 1) <= 0.02


def inputs(line):
    m = line["measures"]
    return [float(m.get(name, 0)) for name in MEASURES] + [float(line["bpm"])]


def load(labels_path, features_path):
    """(x, label, bpm, truth, split) for every line with a counted tempo and a tempo read. label is 1 when the
    other octave is right, 0 when the reading is, None when neither (a wrong tempo no octave fixes)."""
    with open(labels_path) as f:
        labels = {t["id"]: t for t in json.load(f)["tracks"]}
    rows = []
    if not os.path.exists(features_path):
        return rows
    with open(features_path) as f:
        for text in f:
            if not text.strip():
                continue
            line = json.loads(text)
            t = labels.get(line["id"])
            if not t or t.get("bpm") is None or t.get("bpmDisputed") or line["bpm"] <= 0:
                continue
            bpm, truth = float(line["bpm"]), float(t["bpm"])
            label = 0 if close(bpm, truth) else 1 if close(other_octave(bpm), truth) else None
            rows.append({"x": inputs(line), "label": label, "bpm": bpm, "truth": truth, "split": t["split"]})
    return rows


def evaluate(rows, predict):
    """Strict hits over the open readings, the rule's (the reading) and the model's (flip when p > 0.5)."""
    open_rows = [r for r in rows if is_open(r["bpm"])]
    rule = sum(close(r["bpm"], r["truth"]) for r in open_rows)
    if open_rows:
        p = predict(np.array([r["x"] for r in open_rows]))
        chosen = [other_octave(r["bpm"]) if q > 0.5 else r["bpm"] for r, q in zip(open_rows, p)]
    else:
        chosen = []
    model = sum(close(c, r["truth"]) for c, r in zip(chosen, open_rows))
    flips = sum(c != r["bpm"] for c, r in zip(chosen, open_rows))
    return {"tempos": len(rows), "open": len(open_rows), "rule strict": int(rule), "model strict": int(model),
            "flips": int(flips)}


def main(argv):
    from sklearn.linear_model import LogisticRegression

    p = argparse.ArgumentParser(description="Train the octave model.")
    p.add_argument("--data", default=keydata.DEFAULT_DATA)
    p.add_argument("--synth", default=OUT, help="where synth_octave.py wrote its lines and labels")
    p.add_argument("--clip30", default=None,
                   help="GiantSteps' first-30-seconds lines (default: data/giantsteps/features-clip30.jsonl)")
    p.add_argument("--out", default=OUT)
    p.add_argument("--seed", type=int, default=SEED)
    p.add_argument("--heldout", action="store_true")
    a = p.parse_args(argv)

    train = [r for r in load(os.path.join(a.synth, "synth-octave-labels.json"), os.path.join(a.synth, "synth-octave.jsonl"))
             if r["label"] is not None]
    if len({r["label"] for r in train}) < 2:
        sys.exit("the synthetic set needs both octaves; run synth_octave.py")
    xs = np.array([r["x"] for r in train])
    ys = np.array([r["label"] for r in train])
    mean, std = xs.mean(axis=0), xs.std(axis=0)
    std[std < 1e-9] = 1
    model = LogisticRegression(C=1.0, max_iter=2000, random_state=a.seed)
    model.fit((xs - mean) / std, ys)

    def predict(x):
        return model.predict_proba((np.atleast_2d(x) - mean) / std)[:, 1]

    clip30 = a.clip30 or os.path.join(a.data, "giantsteps", "features-clip30.jsonl")
    sets = {
        "previews-71": load(os.path.join(a.data, "previews-71", "labels.json"), os.path.join(a.data, "previews-71", "features.jsonl")),
        "giantsteps 30 s": load(os.path.join(a.data, "giantsteps", "labels.json"), clip30),
    }
    splits = ["tuning"] + (["heldout"] if a.heldout else [])
    results = {"synthetic (fit)": evaluate(train, predict)}
    for name, rows in sets.items():
        for split in splits:
            results[f"{name} {split}"] = evaluate([r for r in rows if r["split"] == split], predict)

    print(f"octave model: logistic regression on {len(train)} synthetic loops ({int(ys.sum())} needing the other octave),"
          f" seed {a.seed}")
    for name, r in results.items():
        print(f"  {name:24} open readings {r['open']:4d} of {r['tempos']:4d}: strict, rule {r['rule strict']},"
              f" model {r['model strict']} ({r['flips']} flips)")
    tuning = [r for n, r in results.items() if n.endswith("tuning") and r["open"]]
    wins = bool(tuning) and all(r["model strict"] >= r["rule strict"] for r in tuning) and \
        any(r["model strict"] > r["rule strict"] for r in tuning)
    print(f"beats the off-beat rule on tuning: {'yes' if wins else 'no'}")

    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "octave-scores.json"), "w") as f:
        json.dump({"seed": a.seed, "training loops": len(train), "results": results, "beats rule on tuning": wins,
                   "coefficients": dict(zip(INPUTS, (model.coef_[0] / std).round(6).tolist()))}, f, indent=1, sort_keys=True)

    version = analyzer_version() + 1
    w = (model.coef_ / std).astype(np.float64)
    b = model.intercept_ - w @ mean
    path = os.path.join(a.out, "TempoOctave.mlmodel")
    coreml.write_dense(
        path, [(w, b, None)], "tempoMeasures", len(INPUTS), "otherOctave", 1, "sigmoid",
        {"analyzerVersion": version, "seed": a.seed, "inputs": ",".join(INPUTS), "trainingLoops": len(train)},
        "Starhop octave model: the probability that the other octave of the tempo read is right.",
    )
    pool = [r for rows in sets.values() for r in rows if r["split"] == "tuning"] or train
    rng = np.random.default_rng(a.seed)
    ref_x = np.array([pool[int(i)]["x"] for i in rng.integers(len(pool), size=100)])
    with open(os.path.join(a.out, "TempoOctave-reference.json"), "w") as f:
        json.dump({"input": "tempoMeasures", "output": "otherOctave", "analyzerVersion": version,
                   "inputs": ref_x.tolist(), "outputs": [[float(v)] for v in predict(ref_x)]}, f)
    print(f"wrote {path} (analyzerVersion {version}) and its 100 reference examples")


if __name__ == "__main__":
    main(sys.argv[1:])
