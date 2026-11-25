#!/usr/bin/env bash
# Compiles the trained models and holds Core ML's outputs to the Python model's (docs/plans/analyzer.md, 3.5).
#
#   Tools/analysis-train/export.sh             compile and check, into build/analysis-train/compiled
#   Tools/analysis-train/export.sh --install   the same, then install the models that ship into StarhopAnalysis
#
# For each of KeyReranker and TempoOctave that train_key.py / train_octave.py wrote under build/analysis-train:
#   1. xcrun coremlcompiler compile  ->  build/analysis-train/compiled/<Model>.mlmodelc
#   2. run its 100 reference examples through Core ML on the CPU (check_model.swift, as the app loads it) and
#      fail unless every output is within 1e-4 of the Python model's
#   3. print the compiled size; both together must stay under 500 KB
# --install copies the checked folders of the models that ship (KeyReranker since analyzer version 5; the octave
# model didn't beat the off-beat rule, MODEL.md) to Packages/StarhopAnalysis/Sources/StarhopAnalysis/Models/, and
# each one's reference examples to the package's test fixtures, where `swift test` holds the installed model to
# them. A new model goes in with a version bump and recorded scores (docs/plans/analyzer.md, step 7).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="$root/build/analysis-train"
compiled="$out/compiled"
py="$root/build/analysis-train-venv/bin/python"
install=0
ships=(KeyReranker)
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
  fixtures="$root/Packages/StarhopAnalysis/Tests/StarhopAnalysisTests/Fixtures"
  mkdir -p "$dest"
  for model in "${ships[@]}"; do
    [[ " ${checked[*]} " == *" $model "* ]] || { echo "export.sh: $model wasn't compiled and checked" >&2; exit 1; }
    rm -rf "$dest/$model.mlmodelc"
    cp -R "$compiled/$model.mlmodelc" "$dest/"
    cp "$out/$model-reference.json" "$fixtures/$model-reference.json"
    echo "installed $dest/$model.mlmodelc ($(du -sk "$dest/$model.mlmodelc" | cut -f1) KB) and its reference examples"
  done
fi
