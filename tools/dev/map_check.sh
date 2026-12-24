#!/bin/bash
# Map seat: unit tests (and, on request, a short import first and a short start of the new map), each through
# the fair queue.   bash tools/dev/map_check.sh [import] [newmap]
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs
ERR='SCRIPT ERROR|Parse Error|Failed to load'
for a in "$@"; do
	[ "$a" = "import" ] && DO_IMPORT=1
	[ "$a" = "newmap" ] && DO_NEWMAP=1
done
if [ -n "$DO_IMPORT" ]; then
	# the class list is written in the first minutes; the asset re-scan after it can take very long: stop it by hand then
	bash /e/rg-wt/gslot.sh map "$G" --headless --path . --import < /dev/null > logs/map_import.log 2>&1
	echo "import done $(date +%H:%M:%S), error lines: $(grep -c -E "$ERR" logs/map_import.log)"
	grep -E "$ERR" -A2 logs/map_import.log | head -30
fi
bash /e/rg-wt/gslot.sh map "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/map_unit.log 2>&1
echo "unit done $(date +%H:%M:%S)"
grep -E "TESTS PASSED|TESTS FAILED|checks," logs/map_unit.log | tail -3
grep -E "$ERR|FAIL:|\[mapaudit\]" -A2 logs/map_unit.log | head -60
if [ -n "$DO_NEWMAP" ]; then
	bash /e/rg-wt/gslot.sh map "$G" --headless --path . --log-file logs/map_newmap.log -- --host --port 24621 --new --nosave --newmap --quit-after-sec 25 < /dev/null > logs/map_newmap_out.log 2>&1
	echo "newmap start done $(date +%H:%M:%S), error lines: $(grep -c -E "$ERR|ERROR" logs/map_newmap_out.log)"
	grep -E "\[planworld\]|\[traffic\]" logs/map_newmap_out.log | head -5
	grep -E "$ERR|ERROR" -A3 logs/map_newmap_out.log | head -60
fi
