#!/bin/bash
# The map seat's checks in ONE slot of the fair queue (one copy of the game at a time, one after the other):
#   bash /e/rg-wt/gslot.sh map bash tools/dev/map_batch.sh [unit] [yard] [rehouse] [audit] [today]
# unit = unit tests, yard = `--newmap --yard` with the ranch tour, rehouse = the re-housing tour on the new map,
# audit = the new map's audit (windowed), today = the re-housing tour's places on today's map (must be unchanged).
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
ERR='SCRIPT ERROR|Parse Error|Failed to load|ERROR'
mkdir -p logs shots/full
for job in "$@"; do
	case "$job" in
	unit)
		"$G" --headless --path . --import < /dev/null > logs/map_import_unit.log 2>&1   # new class names after a merge
		"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/map_unit.log 2>&1
		echo "unit done $(date +%H:%M:%S): $(grep -E 'TESTS PASSED|TESTS FAILED' logs/map_unit.log | tail -1)";;
	yard)
		"$G" --path . -- --host --port 24621 --new --nosave --newmap --yard --shot ranchshot_yard --window 0,0,1280,720 --quit-after-sec 100 < /dev/null > logs/map_yard_out.log 2>&1
		echo "yard done $(date +%H:%M:%S)";;
	rehouse)
		"$G" --path . -- --host --port 24621 --new --nosave --newmap --shot maprehouse --low --window 0,0,1280,720 --quit-after-sec 200 < /dev/null > logs/map_rehouse.log 2>&1
		echo "rehouse done $(date +%H:%M:%S)";;
	audit)
		"$G" --path . -- --host --port 24621 --new --nosave --newmap --shot mapaudit --low --window 0,0,960,540 --quit-after-sec 330 < /dev/null > logs/map_audit_new.log 2>&1
		echo "audit done $(date +%H:%M:%S)";;
	today)
		"$G" --headless --path . -- --host --port 24621 --new --nosave --shot cinema_test --quit-after-sec 60 < /dev/null > logs/map_today.log 2>&1
		echo "today done $(date +%H:%M:%S)";;
	esac
done
