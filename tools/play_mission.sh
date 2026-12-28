#!/bin/bash
# Plays the mission in the browser in three stages. The dev server must be running.
# With OUT=dir it takes screenshots, two stages at a time. Without it the stages run alone, one by one, so the measured speed is real.
cd "$(dirname "$0")/.."; O=$(mktemp -d); BASE="${BASE:-http://localhost:8060}"; SEED="${SEED:-3}"
stage() { LIMIT=135 FROM=$1 TO=$2 SCRIPT=tools/play_mission.mjs node tools/browser_test.mjs "$BASE/?test&menu&safe&seed=$SEED&leg=$1" 1 > "$O/$1" 2>&1; }
if [ -n "${OUT:-}" ]; then stage 0 1 & a=$!; stage 1 2 & b=$!; wait $a; stage 2 4 & c=$!; wait $b $c; else for s in ${STAGES:-0 1 2}; do stage $s $((s == 2 ? 4 : s + 1)); done; fi
for s in 0 1 2; do [ -f "$O/$s" ] && { echo "== stage $s"; cat "$O/$s"; }; done; rm -rf "$O"
