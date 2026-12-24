#!/usr/bin/env bash
# One animal again: build + proof frames + sheets.   tools/art_animal_build.sh pig [--noexport]
# (art_src/scripts/animals/<name>.py -> assets/models/toon/ranch/<name>.glb, shots/full/art_<name>_*.png)
cd "$(dirname "$0")/.." || exit 1
mkdir -p logs
n="$1"; shift
"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup -P "art_src/scripts/animals/$n.py" -- --pics "$@" > "logs/art_$n.log" 2>&1
grep -E "^\[$n\]|Error|Traceback" "logs/art_$n.log"
python tools/art_animal_sheets.py "$n" | grep -c wrote
