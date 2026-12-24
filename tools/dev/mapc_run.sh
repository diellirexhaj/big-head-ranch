#!/bin/bash
# Roads seat (package C): the proof tour in one go (no separate parse check: script errors show in the tour's log).
#   bash /e/rg-wt/gslot.sh mapc bash tools/dev/mapc_run.sh [mode] [extra args...]
#   mode: mapc (pictures + drive + numbers) | mapc_pics | mapc_drive | mapc_region
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
MODE=${1:-mapc}
shift
# a run already waiting in the queue can be told to do another mode
if [ -e logs/mapc_mode_override ]; then MODE=$(cat logs/mapc_mode_override); rm -f logs/mapc_mode_override; fi
mkdir -p logs shots/full
# a short import first (new scripts and class names from master), in the same slot
if [ ! -e logs/mapc_noimport ]; then "$G" --headless --path . --import < /dev/null > logs/mapc_import.log 2>&1; echo "import done $(date +%H:%M:%S)"; fi
"$G" --path . --log-file logs/${MODE}_tour.log -- --host --port 24642 --newmap --new --nosave --shot $MODE --window 0,0,1280,720 --quit-after-sec 720 "$@" < /dev/null > logs/${MODE}_out.log 2>&1
echo "tour $MODE done $(date +%H:%M:%S)"
grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR" -A3 logs/${MODE}_out.log | head -60
grep -E "^\[mapc\]|^\[planroads\]|^\[planworld\]|^\[yard\]" logs/${MODE}_out.log
# in the same slot: the unit tests and the map audit of the new map (package lines), when the tour was the full one
if [ "$MODE" = "mapc" ] || [ "$MODE" = "mapc_drive" ]; then
	[ "$MODE" = "mapc" ] && "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/mapc_unit.log 2>&1
	echo "unit tests: $(grep -a -E "TESTS PASSED|TESTS FAILED|FAIL" logs/mapc_unit.log | tail -3 | tr '
' ' ')"
	grep -a -E "SCRIPT ERROR|Parse Error" logs/mapc_unit.log | head -5
	"$G" --path . --log-file logs/mapaudit_tour.log -- --host --port 24642 --newmap --new --nosave --shot mapaudit --window 0,0,1280,720 --quit-after-sec 400 < /dev/null > logs/mapaudit_out.log 2>&1
	echo "mapaudit done $(date +%H:%M:%S)"
	grep -a -E "^\[mapaudit\]" logs/mapaudit_out.log | head -60
	grep -a -E "SCRIPT ERROR|Parse Error" -A2 logs/mapaudit_out.log | head -20
fi
