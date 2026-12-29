#!/bin/bash
# Builds a copy and zips it for any plain web host, such as itch.io. The local build in dist/web is left alone.
# Output: dist/playtest.zip, with index.html at the top. The host does the compression.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
mkdir -p dist/playtest
"$GODOT" --headless --path godot --export-release Web ../dist/playtest/index.html > dist/playtest.log 2>&1 || { cat dist/playtest.log; exit 1; }
sed -i '' 's|<title>.*</title>|<title>Prototype</title>|' dist/playtest/index.html
rm -f dist/playtest.zip
cd dist/playtest
zip -q -6 ../playtest.zip index.html index.js index.wasm index.pck index.png index.audio.worklet.js index.audio.position.worklet.js
ls -l ../playtest.zip | awk '{printf "%.1f MB  dist/playtest.zip\n", $5/1048576}'
