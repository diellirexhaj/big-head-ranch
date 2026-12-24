#!/bin/bash
# The proof corner's tour on the new map (tools/map_corner_tour.gd), through the fair queue.
#   bash tools/dev/map_corner.sh [seat-name] [port]      (pictures: shots/full/map_corner_*.png)
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
SEAT="${1:-map}"
PORT="${2:-24621}"
mkdir -p logs shots/full
bash /e/rg-wt/gslot.sh "$SEAT" "$G" --path . --log-file logs/map_corner.log -- --host --port "$PORT" --new --nosave --newmap --shot mapcorner --window 0,0,1600,900 --quit-after-sec 150 < /dev/null > logs/map_corner_out.log 2>&1
echo "corner tour done $(date +%H:%M:%S), error lines: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' logs/map_corner_out.log)"
grep -E "\[mapcorner\]|\[planworld\]" logs/map_corner_out.log | head -60
grep -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" -A3 logs/map_corner_out.log | head -40
ls -la shots/full/map_corner_*.png 2>/dev/null
