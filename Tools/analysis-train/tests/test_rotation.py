"""The chroma rotation: a rotated example keeps its label's relation (docs/plans/analyzer.md, step 6)."""

import os
import sys
import unittest

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import keydata  # noqa: E402


def example(rng):
    """A made-up 61-number input whose template scores follow its chroma, as the real ones do."""
    chroma = rng.random(12)
    chroma /= chroma.sum()
    bass = rng.random(12)
    bass /= bass.sum()
    major = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])
    minor = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])
    scores = [np.corrcoef(chroma, np.roll(p, k))[0, 1] for p in (major, minor) for k in range(12)]
    return np.concatenate([chroma, bass, scores, rng.random(12) * 0.1, [rng.random()]])


class RotationTests(unittest.TestCase):
    def setUp(self):
        self.rng = np.random.default_rng(6)

    def test_the_template_winner_moves_with_the_music(self):
        for _ in range(50):
            x = example(self.rng)
            winner = int(np.argmax(x[24:48]))
            for k in range(12):
                rotated = keydata.rotate(x, k)
                self.assertEqual(int(np.argmax(rotated[24:48])), keydata.rotate_key(winner, k))
                # The rotated template scores are the scores of the rotated chroma, recomputed.
                again = example_scores(rotated[:12])
                np.testing.assert_allclose(rotated[24:48], again, atol=1e-9)

    def test_every_relation_survives_a_rotation(self):
        for estimate in range(24):
            for truth in range(24):
                for k in range(12):
                    self.assertEqual(
                        keydata.mirex(keydata.rotate_key(estimate, k), keydata.rotate_key(truth, k)),
                        keydata.mirex(estimate, truth),
                    )

    def test_twelve_steps_come_back_and_tuning_strength_stays(self):
        x = example(self.rng)
        np.testing.assert_array_equal(keydata.rotate(x, 12), x)
        np.testing.assert_array_equal(keydata.rotate(keydata.rotate(x, 5), 7), x)
        self.assertEqual(keydata.rotate(x, 3)[60], x[60])
        self.assertEqual(keydata.rotate_key(keydata.rotate_key(14, 5), 7), 14)
        # A batch rotates row by row.
        batch = np.stack([x, example(self.rng)])
        np.testing.assert_array_equal(keydata.rotate(batch, 4)[1], keydata.rotate(batch[1], 4))

    def test_keys_read_as_the_harness_reads_them(self):
        self.assertEqual(keydata.parse_key("C major"), 0)
        self.assertEqual(keydata.parse_key("Eb minor"), 15)
        self.assertEqual(keydata.parse_key("F# major"), 6)
        self.assertEqual(keydata.parse_key("Gb major"), 6)
        self.assertIsNone(keydata.parse_key("H major"))
        self.assertEqual(keydata.mirex(9 + 12, 0), 0.3)  # A minor for C major: relative
        self.assertEqual(keydata.mirex(7, 0), 0.5)  # G major for C major: fifth
        self.assertEqual(keydata.mirex(12, 0), 0.2)  # C minor for C major: parallel

    def test_real_lines_rotate_like_made_up_ones(self):
        songs = keydata.load("fma-keys") + keydata.load("giantsteps")
        if not songs:
            self.skipTest("no feature lines with keyFeatures in Tools/analysis-eval/data yet")
        for s in songs[:200]:
            for k in (1, 6, 11):
                rotated = keydata.rotate(s["x"], k)
                order = list(np.argsort(-rotated[24:48], kind="stable"))
                self.assertEqual(order[0], keydata.rotate_key(s["template"][0], k))


def example_scores(chroma):
    major = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])
    minor = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])
    return [np.corrcoef(chroma, np.roll(p, k))[0, 1] for p in (major, minor) for k in range(12)]


if __name__ == "__main__":
    unittest.main()
