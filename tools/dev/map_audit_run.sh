#!/bin/bash
# Runs the map audit tour on today's map (tools/map_audit.gd) and draws its pictures.
#   tools/dev/map_audit_run.sh [headless]
# Waits while 4 or more Godot entries are in the task list (the PC has 16 GB and other helpers run too).
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs shots/full
MODE="$1"
waited=0
until [ "$(tasklist | grep -ci -E 'godot|BigHeadRanch')" -lt 4 ] || [ "$waited" -ge "${MAX_WAIT:-600}" ]; do sleep 5; waited=$((waited + 5)); done
echo "waited ${waited}s, $(date +%H:%M:%S)"
# still full after the wait: run without a window (far less memory; no in-game pictures then)
[ "$(tasklist | grep -ci -E 'godot|BigHeadRanch')" -ge 4 ] && MODE="headless" && echo "PC still busy: headless run"
"$G" --headless --path . --check-only --script res://tools/map_audit.gd < /dev/null > logs/mapaudit_check.log 2>&1
if grep -q -E "SCRIPT ERROR|Parse Error|Failed to load" logs/mapaudit_check.log; then
	echo "PARSE FAILED"; grep -E "SCRIPT ERROR|Parse Error|Failed to load|at:" logs/mapaudit_check.log | head -20; exit 1
fi
echo "parse ok $(date +%H:%M:%S)"
HEAD=""
[ "$MODE" = "headless" ] && HEAD="--headless"
"$G" $HEAD --path . --log-file logs/mapaudit.log -- --host --port 24622 --new --nosave --shot mapaudit --quit-after-sec 420 --window 0,0,1280,720 < /dev/null > logs/mapaudit_out.log 2>&1
echo "run exit $? $(date +%H:%M:%S)"
grep -c "\[mapaudit\]" logs/mapaudit_out.log
grep -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" logs/mapaudit_out.log | sort | uniq -c | head -20
if [ -f shots/full/map_audit_today.json ]; then python tools/map_audit_draw.py; fi
