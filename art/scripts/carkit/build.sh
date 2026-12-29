#!/bin/sh
# Model the cars. Give names to do only some, --pictures (and --side) to render them too. Run ../cars.py afterwards.
# The cars go to art/cars; pictures and .blend files go to art/build/cars. After changing a colour or sign, run sheet.mjs first.
set -e
cd "$(dirname "$0")"
names= flags=
for a in "$@"; do case $a in --*) flags="$flags $a";; *) names="$names $a";; esac; done
printf '%s\n' ${names:-$(sed -n "s/^DESIGNS = //p" designs.py | grep -o "car-[a-z]*")} |
  xargs -P 3 -I{} "${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}" -b -t 3 --factory-startup --python-exit-code 1 -P cars.py -- {} $flags
