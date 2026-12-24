#!/usr/bin/env bash
# ALL item icons again with one command (no game needed):  tools/make_icons.sh [id ...]
# 1. Blender renders each item's own model (table: art_src/scripts/icons/icons.json)
# 2. tools/art_icons.py inks and sizes them -> assets/ui/icons/items/<id>.png + shots/full/art_icons_new.png
cd "$(dirname "$0")/.." || exit 1
mkdir -p logs
"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup -P art_src/scripts/icons/render_icons.py -- "$@" > logs/icons_render.log 2>&1
grep -E "^\[icons\]|Error|Traceback" logs/icons_render.log
python tools/art_icons.py
