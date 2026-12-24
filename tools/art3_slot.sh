#!/usr/bin/env bash
# Runs INSIDE one queue slot (bash /e/rg-wt/gslot.sh art3 bash tools/art3_slot.sh [import]):
# an optional import, then the art3 lab (pictures shots/full/art3_game_*.png), both short.
cd "/e/rg-wt/art3" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
mkdir -p logs
if [ "$1" = "import" ]; then
  "$G" --headless --path . --import < /dev/null > logs/art3_import.log 2>&1
  echo "[art3-slot] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/art3_import.log)"
fi
"$G" --path . res://tools/art3_lab.tscn < /dev/null > logs/art3_lab.out 2>&1
echo "[art3-slot] lab done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/art3_lab.out), pictures: $(ls shots/full/art3_game_*.png 2>/dev/null | wc -l)"
