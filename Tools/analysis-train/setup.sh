#!/usr/bin/env bash
# Builds Tools/analysis-train's environment in build/analysis-train-venv (ignored) from requirements.txt.
#
#   Tools/analysis-train/setup.sh
#
# Then, from the repo root (DATA is Tools/analysis-eval/data, or another worktree's while step 4a's lines
# aren't merged):
#   build/analysis-train-venv/bin/python -I Tools/analysis-train/train_key.py --data DATA
#   build/analysis-train-venv/bin/python -I Tools/analysis-train/synth_octave.py
#   build/analysis-train-venv/bin/python -I Tools/analysis-train/train_octave.py --data DATA
#   Tools/analysis-train/export.sh
#   build/analysis-train-venv/bin/python -I -m unittest discover -s Tools/analysis-train/tests
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
venv="$root/build/analysis-train-venv"
[[ -x "$venv/bin/python" ]] || python3 -m venv "$venv"
"$venv/bin/python" -m pip install --quiet --upgrade pip
"$venv/bin/python" -m pip install --quiet -r "$root/Tools/analysis-train/requirements.txt"
"$venv/bin/python" -c "import numpy, sklearn, coremltools; print('numpy', numpy.__version__, 'scikit-learn', sklearn.__version__, 'coremltools', coremltools.__version__)" 2>/dev/null
