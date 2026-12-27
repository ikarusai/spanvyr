#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Build
xcrun swiftc -j 4 -swift-version 6 -warnings-as-errors -target "$(uname -m)-apple-macosx14.0" -D SPANVYR_CLI \
 Sources/{Core,Geometry,Analysis,Extensions,Documents,Rendering}/*.swift CLI/*.swift -o Build/spanvyr
