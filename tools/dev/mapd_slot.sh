#!/bin/bash
# mapd seat: several steps inside ONE queue slot.  bash /e/rg-wt/gslot.sh mapd bash tools/dev/mapd_slot.sh import <shot> <secs> [<shot> <secs> ...]
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs shots/full
if [ "$1" = "check" ]; then
	# parse every file of the package first: a parse error stops the slot at once (no wasted runs)
	shift
	bad=0
	for f in scripts/mapplan/plan_lots.gd scripts/mapplan/plan_houses.gd scripts/mapplan/plan_fences.gd scripts/mapplan/plan_lot_cell.gd scripts/mapplan/plan_lot_site.gd tools/mapd_tour.gd; do
		"$G" --headless --path . --check-only --script "res://$f" < /dev/null > logs/check_one.log 2>&1
		if grep -q -E "SCRIPT ERROR|Parse Error" logs/check_one.log; then
			echo "[mapd] PARSE PROBLEM in $f:"; grep -E "SCRIPT ERROR|Parse Error" -A2 logs/check_one.log | head -12; bad=1
		fi
	done
	[ "$bad" = "1" ] && exit 4
	echo "[mapd] all package files parse $(date +%H:%M:%S)"
fi
if [ "$1" = "import" ]; then
	shift
	echo "[mapd] import start $(date +%H:%M:%S)"
	"$G" --headless --path . --import < /dev/null > logs/import_slot.log 2>&1
	echo "[mapd] import done $(date +%H:%M:%S), error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error' logs/import_slot.log)"
fi
if [ "$1" = "unit" ]; then
	shift
	"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
	echo "[mapd] unit tests: $(grep -E '[0-9]+ checks, [0-9]+ failures' logs/unit.log | tail -1) | $(grep -c 'TESTS PASSED' logs/unit.log) passed lines | error lines $(grep -c -E 'SCRIPT ERROR|Parse Error' logs/unit.log) $(date +%H:%M:%S)"
	grep -E "^FAIL" logs/unit.log | head -10
fi
while [ $# -ge 2 ]; do
	NAME=$1; SECS=$2; shift 2
	echo "[mapd] tour $NAME start $(date +%H:%M:%S)"
	EXTRA=""
	[ "$NAME" = "mapaudit" ] && EXTRA="--low"
	"$G" --path . --log-file "logs/$NAME.log" -- --host --port 24643 --new --nosave --newmap --shot "$NAME" $EXTRA --window 0,0,1600,900 --quit-after-sec "$SECS" < /dev/null > "logs/${NAME}_out.log" 2>&1
	echo "[mapd] tour $NAME done $(date +%H:%M:%S), error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "logs/${NAME}_out.log")"
done
# when logs/also_steps exists: the front-step pictures as well (windowed)
if [ -e logs/also_steps ]; then
	rm -f logs/also_steps
	"$G" --path . --log-file logs/mapd_steps.log -- --host --port 24643 --new --nosave --newmap --shot mapd_steps --window 0,0,1600,900 --quit-after-sec 300 < /dev/null > logs/mapd_steps_out.log 2>&1
	echo "[mapd] tour mapd_steps done $(date +%H:%M:%S), error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/mapd_steps_out.log)"
fi
# when logs/also_all exists: the unit tests and the whole-region audit (headless) in the same slot
if [ -e logs/also_all ]; then
	rm -f logs/also_all
	"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
	echo "[mapd] unit tests: $(grep -c 'TESTS PASSED' logs/unit.log) passed lines, error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/unit.log) $(date +%H:%M:%S)"
	"$G" --headless --path . --log-file logs/mapd_all.log -- --host --port 24643 --new --nosave --newmap --shot mapd_all --quit-after-sec 420 < /dev/null > logs/mapd_all_out.log 2>&1
	echo "[mapd] whole-region audit done $(date +%H:%M:%S), error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/mapd_all_out.log)"
fi
