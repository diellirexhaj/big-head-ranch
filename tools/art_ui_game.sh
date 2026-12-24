#!/usr/bin/env bash
# The art seat's proof screens in the real game, through the PC's queue: one import (new icons and
# scripts), then the UI tour at 1600x900 and at 1280x720. Pictures: shots/full/art_ui_<width>_*.png
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
SLOT="bash /e/rg-wt/gslot.sh art"
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
mkdir -p logs shots/full
if [ "$1" != "noimport" ]; then
  $SLOT "$G" --headless --path . --import < /dev/null > logs/artui_import.log 2>&1
  echo "[art-ui] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/artui_import.log)"
fi
for win in 0,40,1600,900 0,40,1280,720; do
  w=$(echo $win | cut -d, -f3)
  $SLOT "$G" --path . --log-file logs/artui_$w.log -- --host --port 24623 --new --nosave --window $win --shot ext_art_ui --quit-after-sec 100 < /dev/null > logs/artui_$w.out 2>&1
  echo "[art-ui] $w done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/artui_$w.out), pictures: $(ls shots/full/art_ui_${w}_*.png 2>/dev/null | wc -l)"
done
