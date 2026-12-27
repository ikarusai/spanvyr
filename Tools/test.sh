#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Build
options=(-D STUDIO_TESTS)
if [[ "${STUDIO_OPTIMIZED:-0}" == "1" ]]; then
    options+=(-O -whole-module-optimization)
    echo "Swift tests with release optimizations"
fi
sources=(Sources/Core/*.swift Sources/Geometry/*.swift Sources/Analysis/*.swift)
for file in Sources/Extensions/*.swift Sources/Documents/*.swift Sources/Rendering/*.swift Sources/App/{StudioStore,WorkbenchStore}.swift; do
    if [[ -f "$file" ]]; then sources+=("$file"); fi
done
xcrun swiftc -j 4 -swift-version 6 -warnings-as-errors -target "$(uname -m)-apple-macosx14.0" "${options[@]}" \
    "${sources[@]}" Tests/*.swift -o Build/StudioTests
if [[ $# == 1 && "${1:-}" == "--build-only" ]]; then
    exit 0
fi
Build/StudioTests "$@"
