#!/bin/bash
# The check windows use an isolated recovery path and per-process IP denial.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Build
export PYTHONDONTWRITEBYTECODE=1
unset PYTHONOPTIMIZE
mode=auto
optimized=0
for arg in "$@"; do
    case "$arg" in
        --kernel) mode=required ;;
        --optimized) optimized=1 ;;
        *) echo "Usage: Tools/verify.sh [--kernel] [--optimized]" >&2; exit 2 ;;
    esac
done
export STUDIO_OPTIMIZED=$optimized
echo "IKARUS SPANVYR 0.5.0 · local verification"
sw_vers
uname -m
xcrun --sdk macosx --show-sdk-version
xcrun swiftc --version
python3 --version
python3 Tests/source_audit.py
Tools/ci.sh
python3 Tests/integrations.py
cad=/Applications/FreeCAD.app/Contents/Resources/bin/python
if [[ -x "$cad" ]]; then
    "$cad" -I -B --version
    Tools/test.sh --kernel
    python3 Tests/kernel_test.py --required
    python3 Tests/interchange.py --required
    PYTHONPATH=SDK python3 Examples/constraints.py --kernel
    python3 Tests/fixture_evidence.py --kernel
elif [[ "$mode" == required ]]; then
    echo "Local FreeCAD is required for this verification run." >&2
    exit 1
else
    echo "SKIP · no optional FreeCAD interpreter. Running native tests."
    Tools/test.sh
    PYTHONPATH=SDK python3 Examples/constraints.py
    python3 Tests/fixture_evidence.py
fi
Build/StudioTests --examples
python3 Tests/review_example.py
python3 Tests/independent.py
python3 Tests/bridge.py
python3 Tests/challenges.py
python3 Tests/parse_tables.py
if [[ $optimized == 1 ]]; then
    Build/StudioTests --performance
    python3 Tools/build.py --check --optimized workbench ide flow modeling access layouts standalone restore
else
    python3 Tools/build.py --check workbench ide flow modeling access layouts standalone restore
fi
PYTHONPATH=SDK python3 Tests/code_edit.py --native "${STUDIO_SNAPSHOTS:-Build/Snapshots}"
echo "PASS · all requested suites completed"
