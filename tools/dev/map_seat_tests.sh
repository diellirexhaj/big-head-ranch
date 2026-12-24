#!/bin/bash
# The re-housed places' own seat tests, on today's map and on the new map (headless, one after the other, inside
# ONE slot of the queue):   bash /e/rg-wt/gslot.sh map bash tools/dev/map_seat_tests.sh
# Prints the seats' SELFTEST lines; logs in logs/map_seat_<seat>_<map>.log.
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
for seat in cinema cave; do
	for map in today newmap; do
		extra=""
		[ "$map" = "newmap" ] && extra="--newmap"
		"$G" --headless --path . -- --host --port 24621 --new --nosave $extra --shot "ext_${seat}_test" --quit-after-sec 90 < /dev/null > "logs/map_seat_${seat}_${map}.log" 2>&1
		echo "$seat $map: $(grep -E 'SELFTEST|PASS|FAIL' "logs/map_seat_${seat}_${map}.log" | tail -2 | tr '\n' ' ') errors=$(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "logs/map_seat_${seat}_${map}.log")"
	done
done
