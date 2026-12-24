#!/usr/bin/env bash
# The remade farm animals in the running game, in the quick yard world, through the shared queue:
#   tools/art_farm_game.sh [seat]      -> shots/full/art_farm_game_*.png, logs/farm_tour.log (greps the errors)
cd "$(dirname "$0")/.." || exit 1
SEAT="${1:-art1}"
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
SLOT="bash /e/rg-wt/gslot.sh $SEAT"
mkdir -p logs shots/full
$SLOT "$G" --path . --log-file logs/farm_tour.log -- --host --port 24871 --new --nosave --yard --window 0,40,1600,900 --shot ext_art_farm --quit-after-sec 330 < /dev/null > logs/farm_tour.out 2>&1
grep -E "^\[farm\]" logs/farm_tour.log | head -80
echo "--- errors:"
grep -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" logs/farm_tour.log | sort | uniq -c | sort -rn | head -20
