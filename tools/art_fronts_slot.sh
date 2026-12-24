#!/usr/bin/env bash
# Runs INSIDE one queue slot (bash /e/rg-wt/gslot.sh art bash tools/art_fronts_slot.sh [import]):
# an optional import and then the fronts lab, both short, so one wait in line covers both.
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
if [ "$1" = "import" ]; then
  "$G" --headless --path . --import < /dev/null > logs/fronts_import.log 2>&1
  echo "[fronts-slot] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/fronts_import.log)"
fi
"$G" --path . res://tools/art_fronts_lab.tscn < /dev/null > logs/fronts_lab.out 2>&1
echo "[fronts-slot] lab done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/fronts_lab.out), pictures: $(ls shots/full/art_fronts_*.png 2>/dev/null | wc -l)"
if [ -f logs/do_export ]; then
  "$G" --headless --path . res://tools/art_export_models.tscn < /dev/null > logs/export_models.out 2>&1
  echo "[fronts-slot] export done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/export_models.out), models: $(grep -c ' ok$' logs/export_models.out)"
fi
if [ -f logs/do_fronts_game ]; then
  "$G" --path . --log-file logs/fronts_game.log -- --host --port 24623 --new --nosave --yard --window 0,40,1600,900 --shot ext_art_fronts --quit-after-sec 120 < /dev/null > logs/fronts_game.out 2>&1
  echo "[fronts-slot] game tour done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/fronts_game.out), pictures: $(ls shots/full/art_fronts_game_*.png 2>/dev/null | wc -l)"
fi
