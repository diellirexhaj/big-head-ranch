#!/bin/bash
# mapd seat (lots and ordinary buildings of the new map): one tour run through the fair queue (port 24643).
#   bash tools/dev/mapd_run.sh <shot name> [seconds] [--headless]
#   shot names: mapd (all three proof areas), mapd_corner, mapd_shops, mapd_block, mapd_numbers (no pictures)
# The game itself is started by mapd_inner.sh once the queue gives a slot (it first checks that the seat has
# its import cache, so a turn in the queue is never spent on a seat that cannot run yet).
cd "$(dirname "$0")/../.." || exit 1
NAME=${1:-mapd}
SECS=${2:-240}
HEAD=${3:-}
mkdir -p logs shots/full
bash /e/rg-wt/gslot.sh mapd bash tools/dev/mapd_inner.sh "$NAME" "$SECS" "$HEAD" < /dev/null > "logs/${NAME}_out.log" 2>&1
echo "run done $(date +%H:%M:%S)"
echo "error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' "logs/${NAME}_out.log")"
grep -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" -A3 "logs/${NAME}_out.log" | head -60
grep -E "^\[mapd\]|^\[lots\]|^\[planworld\]" "logs/${NAME}_out.log" | head -200
