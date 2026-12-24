#!/bin/bash
# Farm seat: run a command (inside a queue slot) only after this seat's running import has finished.
# usage: bash tools/farm_after_import.sh <gslot pid of the import> <command...>
cd /e/rg-wt/farm || exit 1
IMP="$1"
shift
for i in $(seq 1 240); do
  ls /e/rg-wt/_slots/held /e/rg-wt/_slots/queue 2>/dev/null | grep -q "_farm_$IMP\$" || break
  sleep 5
done
"$@"
