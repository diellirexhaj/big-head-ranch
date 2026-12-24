#!/bin/bash
# rh1 seat (town re-housing): checks in ONE slot of the fair queue, one copy of the game at a time:
#   bash /e/rg-wt/gslot.sh rh1 bash tools/rh1_batch.sh [unit] [town[:ids]] [today] [audit]
# unit = unit tests; town = `--newmap --shot rh1town` (pictures shots/full/rh1_*); today = the casino and arcade
# self-tests on today's map (must be unchanged); audit = the new map's audit.
cd "$(dirname "$0")/.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
ERR='SCRIPT ERROR|Parse Error|Failed to load|ERROR'
mkdir -p logs shots/full
for job in "$@"; do
	case "$job" in
	import)
		"$G" --headless --path . --import < /dev/null > logs/rh1_import.log 2>&1
		echo "import done $(date +%H:%M:%S): errors: $(grep -cE 'SCRIPT ERROR|Parse Error|Failed to load' logs/rh1_import.log) $(grep -c 'Segmentation' logs/rh1_import.log)"
		# (13:00 merge-ready round: the unit tests right after the import, in the same slot)
		"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/rh1_unit.log 2>&1
		echo "unit done $(date +%H:%M:%S): $(grep -E 'TESTS PASSED|TESTS FAILED' logs/rh1_unit.log | tail -1) errors: $(grep -cE "$ERR" logs/rh1_unit.log)";;
	unit)
		"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/rh1_unit.log 2>&1
		echo "unit done $(date +%H:%M:%S): $(grep -E 'TESTS PASSED|TESTS FAILED' logs/rh1_unit.log | tail -1) errors: $(grep -cE "$ERR" logs/rh1_unit.log)";;
	town*)
		# (merge-ready round: pick up master's new scripts first; the full run adds the unit tests)
		"$G" --headless --path . --import < /dev/null > logs/rh1_import.log 2>&1
		echo "import done $(date +%H:%M:%S): errors: $(grep -cE 'SCRIPT ERROR|Parse Error|Failed to load' logs/rh1_import.log)"
		if true; then
			"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/rh1_unit.log 2>&1
			echo "unit done $(date +%H:%M:%S): $(grep -E 'TESTS PASSED|TESTS FAILED' logs/rh1_unit.log | tail -1) errors: $(grep -cE "$ERR" logs/rh1_unit.log)"
		fi
		"$G" --path . -- --host --port 24661 --new --nosave --newmap --shot "rh1${job}" --low --window 0,0,1280,720 --quit-after-sec 300 < /dev/null > logs/rh1_town.log 2>&1
		echo "town done $(date +%H:%M:%S): $(grep -E '\[rh1\] DONE' logs/rh1_town.log) errors: $(grep -cE "$ERR" logs/rh1_town.log)"
		if true; then   # (merge-ready round: the new map's audit in the same slot)
			"$G" --path . -- --host --port 24661 --new --nosave --newmap --shot mapaudit --low --window 0,0,960,540 --quit-after-sec 330 < /dev/null > logs/rh1_audit.log 2>&1
			echo "audit done $(date +%H:%M:%S): $(grep -E 'VERDICT' logs/rh1_audit.log | tail -1)"
		fi;;
	today)
		"$G" --headless --path . -- --host --port 24661 --new --nosave --shot ext_casino_test --quit-after-sec 70 < /dev/null > logs/rh1_today.log 2>&1
		echo "today done $(date +%H:%M:%S): errors: $(grep -cE "$ERR" logs/rh1_today.log)";;
	seats*)
		# the seats' own tests on the new map (reach checks of the re-housed places): money, tuning, casino, arcade
		M=""; [ "$job" = "seats_today" ] || M="--newmap"
		for t in money_test tuning_test casino_test arcade_test; do
			"$G" --headless --path . -- --host --port 24661 --new --nosave $M --shot "ext_$t" --quit-after-sec 90 < /dev/null > "logs/rh1_seat_$t.log" 2>&1
			echo "$t $M: $(grep -E 'PASS|FAIL' "logs/rh1_seat_$t.log" | tail -3 | tr '
' ' ') errors: $(grep -cE "$ERR" "logs/rh1_seat_$t.log")"
		done;;
	audit)
		"$G" --path . -- --host --port 24661 --new --nosave --newmap --shot mapaudit --low --window 0,0,960,540 --quit-after-sec 330 < /dev/null > logs/rh1_audit.log 2>&1
		echo "audit done $(date +%H:%M:%S)";;
	esac
done
