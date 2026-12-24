#!/bin/bash
# The re-housing tour and the cave seat's own test on both maps, in ONE slot (after the builders' audit if it runs).
#   bash /e/rg-wt/gslot.sh map bash tools/dev/map_cave_check.sh [pid to wait for]
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
[ -n "$1" ] && while kill -0 "$1" 2>/dev/null; do sleep 3; done
bash tools/dev/map_batch.sh rehouse
grep -E "\[rehouse\] [a-z]+ \(|DONE" logs/map_rehouse.log
for map in today newmap; do
	extra=""; [ "$map" = "newmap" ] && extra="--newmap"
	"$G" --headless --path . -- --host --port 24621 --new --nosave $extra --shot ext_cave_test --quit-after-sec 90 < /dev/null > "logs/map_seat_cave_${map}.log" 2>&1
	echo "cave $map: $(grep -E 'SELFTEST|PASS|FAIL' "logs/map_seat_cave_${map}.log" | tail -2 | tr '\n' ' ') errors=$(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "logs/map_seat_cave_${map}.log")"
done
