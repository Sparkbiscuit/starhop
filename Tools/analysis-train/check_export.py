"""Holds a compiled model's Core ML outputs to the Python model's reference outputs, within 1e-4.

    python -I Tools/analysis-train/check_export.py MODEL.mlmodelc MODEL-reference.json

The reference file is what train_key.py / train_octave.py wrote: input and output names, the analyzer version,
and 100 input rows with the Python model's outputs. Exit 1 on any difference over 1e-4, or a model whose
metadata names another analyzer version than the reference.
"""

import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coreml  # noqa: E402

TOLERANCE = 1e-4


def check(mlmodelc, reference_path):
    with open(reference_path) as f:
        ref = json.load(f)
    work = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(mlmodelc))), "check")
    got, metadata = coreml.run_compiled(mlmodelc, ref["input"], ref["output"], ref["inputs"], work)
    want = np.asarray(ref["outputs"], dtype=np.float64)
    if got.shape != want.shape:
        return f"shape {got.shape} against {want.shape}"
    worst = float(np.max(np.abs(got - want)))
    if worst > TOLERANCE:
        return f"outputs differ by up to {worst:.2e}"
    if metadata.get("analyzerVersion") != str(ref["analyzerVersion"]):
        return f"metadata analyzerVersion {metadata.get('analyzerVersion')} against {ref['analyzerVersion']}"
    print(f"{os.path.basename(mlmodelc)}: {len(want)} examples, Core ML within {worst:.1e} of Python,"
          f" analyzerVersion {metadata['analyzerVersion']}")
    return None


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__.splitlines()[2].strip())
    problem = check(sys.argv[1], sys.argv[2])
    if problem:
        print(f"{os.path.basename(sys.argv[1])}: {problem}", file=sys.stderr)
        sys.exit(1)
