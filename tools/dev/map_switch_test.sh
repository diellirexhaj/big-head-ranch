#!/bin/bash
# The unit tests as they will run once MapPlan.DEFAULT_ON is true (BHR_NEWMAP=1 turns the new map on the same way):
#   bash /e/rg-wt/gslot.sh map bash tools/dev/map_switch_test.sh
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
BHR_NEWMAP=1 "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/map_unit_newmap.log 2>&1
echo "unit (new map on) $(date +%H:%M:%S): $(grep -E 'TESTS PASSED|TESTS FAILED' logs/map_unit_newmap.log | tail -1) $(grep -E 'checks,' logs/map_unit_newmap.log | tail -1)"
grep -E "^FAIL" logs/map_unit_newmap.log | head -30
