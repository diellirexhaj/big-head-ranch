#!/bin/bash
# Haul seat: one queue slot for import + unit tests + the solo picture tour (call it through gslot).
cd "/e/rg-wt/haul" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs shots/full
"$G" --headless --path . --import < /dev/null > logs/import3.log 2>&1
echo "== import errors"; grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/import3.log | head -20
"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
echo "== unit"; grep -E "TESTS PASSED|TESTS FAILED|FAIL|haul" logs/unit.log | head -30
echo "== unit errors"; grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR" logs/unit.log | head -20
if [ "$1" != "notour" ]; then
  "$G" --path . --log-file logs/tour.log -- --host --port 24636 --new --nosave --yard --name Host --window 0,0,1280,720 \
    --shot ext_haul --quit-after-sec 240 < /dev/null > logs/tour.out 2>&1
  echo "== tour"; grep -E "\[haul\]" logs/tour.log | tail -80
  echo "== tour errors"; grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR" logs/tour.log | head -30
fi
