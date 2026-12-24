#!/bin/bash
# Roads seat (package C of the new map): the proof tour, through the fair queue.
#   bash tools/dev/mapc_tour.sh [mode] [headless]
#   mode: mapc (pictures + drive + numbers, default) | mapc_pics | mapc_drive
#   headless: no window, no pictures (numbers and the drive log only; light on memory)
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
MODE=${1:-mapc}
HEAD=""
TAG=$MODE
if [ "$2" = "headless" ]; then HEAD="--headless"; TAG=${MODE}_headless; fi
mkdir -p logs shots/full
if [ "$3" = "aftercheck" ]; then
	# queued right behind tools/dev/mapc_check.sh: run only when that check has finished and the scripts parse
	bash /e/rg-wt/gslot.sh mapc bash -c 'for i in $(seq 1 150); do [ -e logs/mapc_check_done ] && break; sleep 2; done; [ -e logs/mapc_parse_ok ] || { echo "parse check not passed: tour not started"; exit 3; }; exec "$0" "$@"' "$G" $HEAD --path . --log-file logs/${TAG}.log -- --newmap --new --nosave --shot $MODE --window 0,0,1280,720 --quit-after-sec 340 < /dev/null > logs/${TAG}_out.log 2>&1
else
bash /e/rg-wt/gslot.sh mapc "$G" $HEAD --path . --log-file logs/${TAG}.log -- --newmap --new --nosave --shot $MODE --window 0,0,1280,720 --quit-after-sec 340 < /dev/null > logs/${TAG}_out.log 2>&1
fi
echo "tour $TAG done $(date +%H:%M:%S)"
grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR" -A3 logs/${TAG}_out.log | head -80
grep -E "^\[mapc\]|^\[planroads\]|^\[planworld\]" logs/${TAG}_out.log
