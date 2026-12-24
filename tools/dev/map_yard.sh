#!/bin/bash
# The small test world on the new map (`--newmap --yard`): unit tests first (unless "nounit"), then the ranch
# picture tour on it. Each run goes through the fair queue.   bash tools/dev/map_yard.sh [nounit]
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
ERR='SCRIPT ERROR|Parse Error|Failed to load'
mkdir -p logs shots
if [ "$1" != "nounit" ]; then
	bash /e/rg-wt/gslot.sh map "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/map_unit.log 2>&1
	echo "unit done $(date +%H:%M:%S)"
	grep -E "TESTS PASSED|TESTS FAILED|checks," logs/map_unit.log | tail -3
	grep -E "$ERR|FAIL:|\[mapaudit\]|\[mapplan\]" -A2 logs/map_unit.log | head -40
fi
bash /e/rg-wt/gslot.sh map "$G" --path . --log-file logs/map_yard.log -- --host --port 24621 --new --nosave --newmap --yard --shot ranchshot_yard --window 0,0,1280,720 --quit-after-sec 120 < /dev/null > logs/map_yard_out.log 2>&1
echo "yard run done $(date +%H:%M:%S), error lines: $(grep -c -E "$ERR|ERROR" logs/map_yard_out.log)"
grep -E "\[yard\]|\[planworld\]|\[ranch\]" logs/map_yard_out.log | head -20
grep -E "$ERR|ERROR" -A3 logs/map_yard_out.log | head -50
ls shots/ranchshot_yard_*.png 2>/dev/null | head -12
