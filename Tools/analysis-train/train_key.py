"""Trains the key reranker (docs/plans/analyzer.md, 3.5) and prints its tuning scores against the template order.

    build/analysis-train-venv/bin/python -I Tools/analysis-train/train_key.py [--data DIR] [--out DIR] [--heldout]

- Trains on fma-keys' `train` split (CC BY, CC0 and public-domain tracks, confirmed keys only), each song
  rotated through all twelve keys with its label (`keydata.rotate`): twelve times the data, exact labels.
- Never GiantSteps (evaluation only), never Apple previews, never anyone's own files.
- 61 inputs, two hidden layers (128 and 64, ReLU), 24 outputs with softmax; a fixed seed, so two runs give the
  same model. The inputs' scaling is folded into the first layer, so the app feeds the raw KeyFeatures.
- The app takes the model's order within the template's top five. The scores below are that, against the
  template order alone, on fma-keys tuning and giantsteps tuning. --heldout adds the held-out splits: run it
  once per TestFlight cut at most.
- Writes KeyReranker.mlmodel, the 100 reference examples step 7's Swift test checks, and key-scores.json, all
  under --out (build/analysis-train by default, ignored). export.sh compiles and checks the model.

Feature lines are read as data from --data (Tools/analysis-eval/data by default; point it at another worktree's
data/ while step 4a's lines aren't merged). Rerun it whenever more lines land.
"""

import argparse
import json
import os
import re
import sys
import warnings

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coreml  # noqa: E402
import keydata  # noqa: E402

SEED = 2026
TOP = 5  # the model reorders the template's top five


def analyzer_version():
    """`Analyzer.version` as the package has it."""
    path = os.path.join(keydata.REPO, "Packages", "StarhopAnalysis", "Sources", "StarhopAnalysis", "Analyzer.swift")
    with open(path) as f:
        return int(re.search(r"public static let version = (\d+)", f.read()).group(1))


def augment(xs, ys):
    """Every song in all twelve keys."""
    out_x = np.concatenate([keydata.rotate(xs, k) for k in range(12)])
    out_y = np.concatenate([[keydata.rotate_key(y, k) for y in ys] for k in range(12)])
    return out_x, out_y


def train(xs, ys, hidden, seed, alpha=1.0, epochs=50):
    from sklearn.neural_network import MLPClassifier

    mean = xs.mean(axis=0)
    std = xs.std(axis=0)
    std[std < 1e-9] = 1
    model = MLPClassifier(
        hidden_layer_sizes=hidden, activation="relu", solver="adam", alpha=alpha, batch_size=64,
        learning_rate_init=1e-3, max_iter=epochs, shuffle=True, random_state=seed, tol=0, n_iter_no_change=10_000,
    )
    with warnings.catch_warnings():
        warnings.simplefilter("ignore")  # "maximum iterations reached" is the plan: a fixed number of epochs
        model.fit((xs - mean) / std, ys)
    return model, mean, std


def probabilities(model, mean, std, xs):
    p = model.predict_proba((np.atleast_2d(xs) - mean) / std)
    # sklearn orders columns by class label; every one of the 24 is in training, so this is the key index.
    assert list(model.classes_) == list(range(24))
    return p


def reranked(template, probs):
    """The template's top five in the model's order, then the rest of the template order."""
    head = sorted(template[:TOP], key=lambda k: -probs[k])
    return head + template[TOP:]


def layers(model, mean, std):
    """The network as (W, b, activation) with the input scaling folded into the first layer."""
    out = []
    for i, (w, b) in enumerate(zip(model.coefs_, model.intercepts_)):
        w = w.T.astype(np.float64)
        b = b.astype(np.float64)
        if i == 0:
            b = b - w @ (mean / std)
            w = w / std
        out.append((w, b, "relu" if i < len(model.coefs_) - 1 else None))
    return out


def evaluate(songs, model, mean, std):
    if not songs:
        return {"template": {"n": 0}, "reranked": {"n": 0}, "model alone": {"n": 0}, "truth in template top five": 0}
    xs = np.stack([s["x"] for s in songs])
    probs = probabilities(model, mean, std, xs)
    truths = [s["truth"] for s in songs]
    templates = [s["template"] for s in songs]
    return {
        "template": keydata.scores(templates, truths),
        "reranked": keydata.scores([reranked(t, p) for t, p in zip(templates, probs)], truths),
        "model alone": keydata.scores([list(np.argsort(-p, kind="stable")) for p in probs], truths),
        "truth in template top five": int(sum(t in tpl[:TOP] for t, tpl in zip(truths, templates))),
    }


def main(argv):
    p = argparse.ArgumentParser(description="Train the key reranker.")
    p.add_argument("--data", default=keydata.DEFAULT_DATA)
    p.add_argument("--out", default=os.path.join(keydata.REPO, "build", "analysis-train"))
    p.add_argument("--seed", type=int, default=SEED)
    p.add_argument("--hidden", default="128,64")
    # Strong L2 and few epochs: about 300 songs can't hold 18,000 free weights. Chosen on tuning (MODEL.md).
    p.add_argument("--alpha", type=float, default=1.0, help="L2 penalty")
    p.add_argument("--epochs", type=int, default=50)
    p.add_argument("--heldout", action="store_true", help="also score the held-out splits (rarely)")
    p.add_argument("--no-export", action="store_true")
    a = p.parse_args(argv)
    hidden = tuple(int(v) for v in a.hidden.split(","))

    fma = keydata.load("fma-keys", a.data)
    giant = keydata.load("giantsteps", a.data)
    training = [s for s in fma if s["split"] == "train" and s["confirmed"]]
    if not training:
        sys.exit(f"no fma-keys training lines with keyFeatures under {a.data}")
    mismatch = sum(s["template"][0] != s["line_key"] for s in fma + giant)
    xs, ys = augment(np.stack([s["x"] for s in training]), [s["truth"] for s in training])
    model, mean, std = train(xs, ys, hidden, a.seed, a.alpha, a.epochs)
    weights = sum(w.size + b.size for w, b in zip(model.coefs_, model.intercepts_))

    groups = {
        "fma-keys tuning": [s for s in fma if s["split"] == "tuning" and s["confirmed"]],
        "giantsteps tuning": [s for s in giant if s["split"] == "tuning" and s["confirmed"]],
        "fma-keys train (fit)": training,
    }
    if a.heldout:
        groups["fma-keys held-out"] = [s for s in fma if s["split"] == "heldout" and s["confirmed"]]
        groups["giantsteps held-out"] = [s for s in giant if s["split"] == "heldout" and s["confirmed"]]
    results = {name: evaluate(songs, model, mean, std) for name, songs in groups.items()}

    print(f"key reranker: {len(training)} training songs x 12 keys = {len(ys)} examples, hidden {hidden},"
          f" {weights} weights, L2 {a.alpha}, {a.epochs} epochs, seed {a.seed}")
    if mismatch:
        print(f"NOTE: {mismatch} lines whose template order doesn't start at the line's own key")
    for name, r in results.items():
        print(f"\n{name}: {r['template'].get('n', 0)} confirmed keys, truth in the template's top five"
              f" {r['truth in template top five']}")
        for kind in ("template", "reranked", "model alone"):
            print(f"  {kind:12} {keydata.describe(r[kind])}")
    wins = all(results[g]["reranked"].get("exact", 0) > results[g]["template"].get("exact", 0)
               for g in ("fma-keys tuning", "giantsteps tuning") if results[g]["template"].get("n"))
    print(f"\nbeats the template order on exact in every tuning split: {'yes' if wins else 'no'}")

    os.makedirs(a.out, exist_ok=True)
    summary = {
        "seed": a.seed, "hidden": list(hidden), "alpha": a.alpha, "epochs": a.epochs, "weights": int(weights),
        "training songs": len(training),
        "training examples": int(len(ys)), "results": results, "beats template on tuning": wins,
    }
    with open(os.path.join(a.out, "key-scores.json"), "w") as f:
        json.dump(summary, f, indent=1, sort_keys=True, default=int)
    if a.no_export:
        return

    version = analyzer_version() + 1
    path = os.path.join(a.out, "KeyReranker.mlmodel")
    coreml.write_dense(
        path, layers(model, mean, std), "keyFeatures", keydata.N_INPUTS, "keyProbabilities", 24, "softmax",
        {"analyzerVersion": version, "seed": a.seed, "inputs": ",".join(keydata.FEATURE_ORDER),
         "outputs": "C..B major, then C..B minor", "trainingSongs": len(training), "alpha": a.alpha,
         "epochs": a.epochs},
        "Starhop key reranker: the 24 keys' probabilities from the whole-file KeyFeatures.",
    )
    # 100 reference examples for the export check and step 7's Swift test: tuning songs, each in a rotated key.
    pool = groups["fma-keys tuning"] + groups["giantsteps tuning"] or training
    rng = np.random.default_rng(a.seed)
    picks = [pool[i % len(pool)] for i in range(100)]
    ref_x = np.stack([keydata.rotate(s["x"], int(rng.integers(12))) for s in picks])
    ref_p = probabilities(model, mean, std, ref_x)
    with open(os.path.join(a.out, "KeyReranker-reference.json"), "w") as f:
        json.dump({"input": "keyFeatures", "output": "keyProbabilities", "analyzerVersion": version,
                   "inputs": ref_x.tolist(), "outputs": ref_p.tolist()}, f)
    print(f"wrote {path} (analyzerVersion {version}, the version that ships it) and its 100 reference examples")


if __name__ == "__main__":
    main(sys.argv[1:])
