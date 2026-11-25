#!/usr/bin/env bash
# Compiles the trained models and holds Core ML's outputs to the Python model's (docs/plans/analyzer.md, 3.5).
#
#   Tools/analysis-train/export.sh             compile and check, into build/analysis-train/compiled
#   Tools/analysis-train/export.sh --install   the same, then copy the .mlmodelc folders into StarhopAnalysis
#
# For each of KeyReranker and TempoOctave that train_key.py / train_octave.py wrote under build/analysis-train:
#   1. xcrun coremlcompiler compile  ->  build/analysis-train/compiled/<Model>.mlmodelc
#   2. run its 100 reference examples through Core ML on the CPU (check_model.swift, as the app loads it) and
#      fail unless every output is within 1e-4 of the Python model's
#   3. print the compiled size; both together must stay under 500 KB
# --install copies the checked folders to Packages/StarhopAnalysis/Sources/StarhopAnalysis/Models/. That's step 7's
# move, with its version bump and recorded scores: the models stay out of the app until then.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="$root/build/analysis-train"
compiled="$out/compiled"
py="$root/build/analysis-train-venv/bin/python"
install=0
case "${1:-}" in
  "") ;;
  --install) install=1 ;;
  *) sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
[[ -x "$py" ]] || { echo "export.sh: no environment; run Tools/analysis-train/setup.sh first" >&2; exit 1; }

mkdir -p "$compiled"
total=0
checked=()
for model in KeyReranker TempoOctave; do
  src="$out/$model.mlmodel"
  if [[ ! -f "$src" ]]; then
    echo "$model: not trained yet ($src), skipped"
    continue
  fi
  rm -rf "$compiled/$model.mlmodelc"
  "$root/Tools/time-limit.sh" 300 xcrun coremlcompiler compile "$src" "$compiled" > /dev/null
  "$py" -I "$here/check_export.py" "$compiled/$model.mlmodelc" "$out/$model-reference.json"
  size=$(du -sk "$compiled/$model.mlmodelc" | cut -f1)
  total=$((total + size))
  echo "$model: compiled, $size KB"
  checked+=("$model")
done
echo "together: $total KB (limit 500)"
(( total < 500 )) || { echo "export.sh: over 500 KB" >&2; exit 1; }

if (( install )); then
  dest="$root/Packages/StarhopAnalysis/Sources/StarhopAnalysis/Models"
  mkdir -p "$dest"
  for model in "${checked[@]}"; do
    rm -rf "$dest/$model.mlmodelc"
    cp -R "$compiled/$model.mlmodelc" "$dest/"
    echo "installed $dest/$model.mlmodelc"
  done
fi
