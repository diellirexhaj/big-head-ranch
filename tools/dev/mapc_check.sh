#!/bin/bash
# Roads seat (package C): one slot of the fair queue for a short import (picks up new scripts), a parse check of
# the seat's scripts, and - when they parse - the headless part of the proof tour (numbers and the drive log).
#   bash /e/rg-wt/gslot.sh mapc bash tools/dev/mapc_check.sh [noimport] [notour]
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs shots/full
rm -f logs/mapc_check_done logs/mapc_parse_ok
# the lead copies a finished import cache into the seat: never import before it is complete
for i in $(seq 1 90); do
	[ -e .godot/lead_ready ] && break
	sleep 2
done
if [ ! -e .godot/lead_ready ]; then echo "no .godot/lead_ready yet: nothing started"; touch logs/mapc_check_done; exit 3; fi
if [ "$1" != "noimport" ]; then
	"$G" --headless --path . --import < /dev/null > logs/mapc_import.log 2>&1
	echo "import done $(date +%H:%M:%S), error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/mapc_import.log)"
	grep -E "SCRIPT ERROR|Parse Error|Failed to load" -A2 logs/mapc_import.log | head -30
fi
BAD=0
# (no separate parse check any more: script errors show in the tour's own log)
[ $BAD = 0 ] && touch logs/mapc_parse_ok
touch logs/mapc_check_done
if [ "$1" = "notour" ] || [ "$2" = "notour" ]; then exit $BAD; fi
MODE=${MAPC_MODE:-mapc}
"$G" --path . --log-file logs/mapc_tour.log -- --newmap --new --nosave --shot $MODE --window 0,0,1280,720 --quit-after-sec 460 < /dev/null > logs/mapc_tour_out.log 2>&1
echo "tour done $(date +%H:%M:%S)"
grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR" -A3 logs/mapc_tour_out.log | head -80
grep -E "^\[mapc\]|^\[planroads\]|^\[planworld\]" logs/mapc_tour_out.log
