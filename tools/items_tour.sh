#!/bin/bash
# Items seat: the picture tour (windowed, pictures into shots/full/items_*.png), through the fair queue.
# usage: bash tools/items_tour.sh [extra game flags, e.g. --yard]
cd /e/rg-wt/items || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs shots/full
rm -f logs/tour.out
bash /e/rg-wt/gslot.sh items "$G" --path . -- --host --port 24632 --new --nosave --shot ext_items --name Host --window 0,0,1280,720 --quit-after-sec 330 "$@" < /dev/null > logs/tour.out 2>&1
echo "=== tour"
grep -E "\[items\]|\[gslot\]" logs/tour.out | cut -c1-330
echo "=== error lines"
grep -n -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" logs/tour.out | cut -c1-240 | head -30
echo "=== end"
