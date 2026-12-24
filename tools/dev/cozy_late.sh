#!/bin/bash
# Cozy seat on the new map: a friend joins (and runs the standard flow test) while the host is inside a house.
# Both queue tickets are taken at once; the friend's copy waits in its slot for "[cozy] LATE inside".
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs
rm -f logs/cozy_late_host.log logs/cozy_late_friend.log
bash /e/rg-wt/gslot.sh interiors bash tools/dev/cozy_late_host.sh < /dev/null &
HP=$!
sleep 2
bash /e/rg-wt/gslot.sh interiors bash tools/dev/cozy_late_friend.sh < /dev/null
wait $HP
echo "== host"; grep -E "\[cozy\]|\[flow|SCRIPT ERROR|Parse Error|Failed to load" logs/cozy_late_host.log | head -60
echo "== friend"; grep -E "\[cozy\]|\[flow\] (FAIL|DONE)|SCRIPT ERROR|Parse Error|Failed to load" logs/cozy_late_friend.log | head -60
