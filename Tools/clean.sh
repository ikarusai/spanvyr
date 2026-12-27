#!/bin/bash
# Rebuild a trusted source snapshot. Deny IP to the tests and example programs.
set -euo pipefail
cd "$(dirname "$0")/.."
here="$PWD"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/SpanvyrReproduction.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
if [[ $# -eq 0 ]]; then
    git clone -q --no-hardlinks --local . "$scratch/rebuilt"
    cd "$scratch/rebuilt"
    git remote remove origin
    test -z "$(git status --porcelain)"
else
    archive=$(python3 -c 'import os,sys;print(os.path.abspath(sys.argv[1]))' "$1")
    python3 -I -B Tools/package.py --verify-archive "$archive"
    ditto -x -k "$1" "$scratch"
    cd "$scratch/IKARUS-SPANVYR-0.5.0-Source"
fi
policy='(version 1)(allow default)(deny network-outbound (remote ip "*:*"))(deny network-inbound (local ip "*:*"))'
offline() { /usr/bin/sandbox-exec -p "$policy" "$@"; }
if [[ $# -gt 0 ]]; then
    offline python3 -I -B Tools/package.py
    cmp "Deliverables/IKARUS-SPANVYR-0.5.0-Source.zip" "$archive"
    echo "PASS · source ZIP rebuilt byte for byte from inventory"
fi
offline Tools/ci.sh
offline python3 -B Tests/integrations.py
# Xcode's macro host creates its own sandbox, which macOS cannot nest.
# Keep Swift compilation separate from the IP-restricted test process.
Tools/test.sh --build-only
offline Build/StudioTests --cpu
python3 -B Tools/build.py
codesign --verify --strict "./IKARUS SPANVYR.app"
for item in before.json before.md after.json after.md beam.stl fixture.obj analysis.json candidates.csv corrected.spanvyr; do
    cmp "Build/CI/$item" "$here/Evidence/Fixture/$item"
done
offline python3 -B - Build/CI/Gantry "$here/Evidence/Gantry" <<'PY'
from pathlib import Path
import sys

def outputs(folder):
    # CoreGraphics PDFs include generation metadata. Swift tests read back the
    # text and page structure. Compare the deterministic products byte for byte.
    return {p.relative_to(folder): p.read_bytes() for p in folder.rglob("*")
            if p.is_file() and p.suffix != ".pdf"}

actual, expected = (outputs(Path(folder)) for folder in sys.argv[1:])
if actual.keys() != expected.keys() or len(expected) != 26:
    raise SystemExit(f"Gantry file inventory changed ({len(actual)} built, {len(expected)} recorded).")
for path in sorted(expected):
    if actual[path] != expected[path]:
        raise SystemExit(f"Changed output: {path}")
PY
for state in initial clear short; do
    for file in json md txt spanvyr; do
        cmp "Build/CI/CodeEdit/$state.$file" "$here/Evidence/CodeEdit/$state.$file"
    done
done
if [[ "${STUDIO_CLEAN_WINDOW:-0}" == 1 ]]; then
    # check_entry.py first checks its loopback control outside the sandbox,
    # then starts the native test process with IP explicitly denied.
    STUDIO_SNAPSHOTS=Build/Window python3 -B Tools/build.py --check workbench
    offline /usr/bin/env PYTHONPATH=SDK python3 -B Tests/code_edit.py --native Build/Window
fi
echo "PASS · clean app build, offline native tests, SDK, CLI and MCP. Reproduced 9 fixture, 26 gantry and 12 shared code files byte for byte."
