#!/bin/bash
# Listens to the street and watches it move, in two layouts at once. The dev server must be running. OUT=dir also saves pictures.
cd "$(dirname "$0")/.."
T=$(mktemp -d); n=0
for k in 3 5; do INJECT=tools/hear.js SCRIPT=tools/play_life.mjs LIMIT=90 W=1280 H=720 node tools/browser_test.mjs "${BASE:-http://localhost:8060}/?map=mission&test&safe&empty&seed=$k" 1 > $T/$k 2>&1 & done; wait
for k in 3 5; do echo "== seed $k"; cat $T/$k; grep -q "ALL PASSED" $T/$k || n=1; done; exit $n
