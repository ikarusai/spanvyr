#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PYTHONDONTWRITEBYTECODE=1
unset PYTHONOPTIMIZE
Tools/cli.sh
output=Build/CI
if [[ -e "$output" ]]; then
    mv "$output" "$(mktemp -d Build/prior-ci.XXXXXX)/CI"
fi
PYTHONPATH=SDK python3 Examples/fixture.py "$output"
model="$output/corrected.spanvyr"
Build/spanvyr validate "$model" --output "$output/validation.json"
Build/spanvyr build "$model" --output "$output/model.json"
Build/spanvyr simulate "$model" --output "$output/analysis.json"
Build/spanvyr export "$model" --format sweep --output "$output/candidates.csv"
Build/spanvyr test "$model" --format md --output "$output/checks.md"
Build/spanvyr test "$model" --output "$output/checks.json"
python3 Tests/ide.py
PYTHONPATH=SDK python3 Examples/gantry.py "$output/Gantry"
PYTHONPATH=SDK python3 Tests/workbench.py "$output/Gantry"
PYTHONPATH=SDK python3 Tests/code_edit.py --output "$output/CodeEdit"
python3 Tests/release.py
Build/spanvyr diff "$model" --against "Examples/Beam fixture.spanvyr" --output "$output/fixture-diff.json"
Build/spanvyr diff "$output/Gantry/workshop/model.spanvyr" --against "Examples/Adjustable gantry.spanvyr" --output "$output/gantry-diff.json"
