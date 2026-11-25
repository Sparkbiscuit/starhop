"""The export: Core ML's outputs match the Python model's on 100 examples within 1e-4, and training twice
gives the same model (docs/plans/analyzer.md, step 6). Needs Xcode's coremlcompiler and swift."""

import os
import shutil
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import coreml  # noqa: E402
import keydata  # noqa: E402
import train_key  # noqa: E402

WORK = os.path.join(keydata.REPO, "build", "analysis-train", "test-export")


def made_up(n, seed):
    rng = np.random.default_rng(seed)
    xs = rng.random((n, keydata.N_INPUTS))
    ys = rng.integers(0, 24, size=n)
    return train_key.augment(xs, ys)


class ExportTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        shutil.rmtree(WORK, ignore_errors=True)
        os.makedirs(WORK)

    def test_core_ml_matches_python_on_100_examples(self):
        xs, ys = made_up(40, 1)
        model, mean, std = train_key.train(xs, ys, (16, 8), seed=3, epochs=5)
        path = os.path.join(WORK, "Tiny.mlmodel")
        coreml.write_dense(path, train_key.layers(model, mean, std), "keyFeatures", keydata.N_INPUTS,
                           "keyProbabilities", 24, "softmax", {"analyzerVersion": 99}, "test")
        compiled = coreml.compile_model(path, WORK)
        rows = np.random.default_rng(2).random((100, keydata.N_INPUTS)) * 2
        got, metadata = coreml.run_compiled(compiled, "keyFeatures", "keyProbabilities", rows, WORK)
        want = train_key.probabilities(model, mean, std, rows)
        self.assertLess(float(np.max(np.abs(got - want))), 1e-4)
        self.assertEqual(metadata.get("analyzerVersion"), "99")

    def test_the_folded_scaling_is_the_same_network(self):
        xs, ys = made_up(30, 4)
        model, mean, std = train_key.train(xs, ys, (16, 8), seed=5, epochs=5)
        rows = np.random.default_rng(7).random((20, keydata.N_INPUTS))
        h = rows
        for w, b, activation in train_key.layers(model, mean, std):
            h = h @ w.T + b
            if activation == "relu":
                h = np.maximum(h, 0)
        h = np.exp(h - h.max(axis=1, keepdims=True))
        np.testing.assert_allclose(h / h.sum(axis=1, keepdims=True), train_key.probabilities(model, mean, std, rows), atol=1e-9)

    def test_training_twice_gives_the_same_model(self):
        xs, ys = made_up(30, 8)
        a = train_key.train(xs, ys, (16, 8), seed=9, epochs=5)
        b = train_key.train(xs, ys, (16, 8), seed=9, epochs=5)
        rows = np.random.default_rng(10).random((10, keydata.N_INPUTS))
        np.testing.assert_array_equal(train_key.probabilities(*a, rows), train_key.probabilities(*b, rows))


if __name__ == "__main__":
    unittest.main()
