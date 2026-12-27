#!/bin/bash
# Requires the isolated Python 3.12 QA environment in Docs/Developer.md.
set -euo pipefail
cd "$(dirname "$0")/.."
ruff check --no-cache --select E9,F63,F7,F82,F401 SDK Tests Tools Integrations Plugins Bridge Examples
mypy --cache-dir=Build/mypy --check-untyped-defs SDK/spanvyr
bandit -q -r -ll SDK Integrations Plugins Bridge
zizmor --offline --no-progress .github/workflows
python3 -I -B Tools/sbom.py --check
pip-audit --disable-pip --require-hashes -r Tools/qa.txt
echo 'PASS · Ruff, mypy, Bandit medium and higher, offline workflow audit and locked QA dependencies'
