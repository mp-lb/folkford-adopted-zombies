#!/bin/bash
# Exports the web build to dist/web and pre-compresses it. Pass "debug" for a debug build.
# FAST=1 compresses lightly for quick test builds. Unchanged files are never compressed twice.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
WEB="${WEB:-web}"  # another name keeps a build apart from the one being played
mkdir -p "dist/$WEB"
"$GODOT" --headless --path godot --export-"${1:-release}" Web "../dist/$WEB/index.html"
cd "dist/$WEB"
for f in index.wasm index.pck index.js; do
  sum="$(shasum -a 256 "$f" | cut -c1-64)-${FAST:-0}"
  [ -f "$f.br" ] && [ "$(cat "$f.sum" 2>/dev/null)" = "$sum" ] && continue
  { Q=$([ -n "${FAST:-}" ] && echo 3 || echo 9) node -e 'const z=require("zlib"),fs=require("fs"),f=process.argv[1];fs.writeFileSync(f+".br",z.brotliCompressSync(fs.readFileSync(f),{params:{[z.constants.BROTLI_PARAM_QUALITY]:+process.env.Q,[z.constants.BROTLI_PARAM_LGWIN]:24}}))' "$f" && echo "$sum" > "$f.sum"; } &
done
wait
ls -l index.wasm{,.br} index.pck{,.br} index.js{,.br} | awk '{printf "%8.2f MB  %s\n", $5/1048576, $9}'
