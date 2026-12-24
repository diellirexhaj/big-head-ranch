#!/bin/bash
# Hunt seat: one queue slot for the import, the unit tests and the farm-butchering pictures, one after another.
# usage: tools/hunt_batch.sh [farm_secs]
cd "/e/rg-wt/hunt" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
fs="${1:-170}"
rm -f logs/import_ok.flag logs/batch_done.flag
export G fs
bash /e/rg-wt/gslot.sh hunt bash -c '
  "$G" --headless --path . --import < /dev/null > logs/import.log 2>&1
  touch logs/import_ok.flag
  "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
  "$G" --path . -- --host --port 24636 --new --nosave --yard --name Host --window 0,40,1280,720 --shot ext_hunt_farm --quit-after-sec "$fs" < /dev/null > logs/ext_hunt_farm.log 2>&1
  touch logs/batch_done.flag
' < /dev/null > logs/batch.log 2>&1
echo "[hunt_batch] done"
grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/import.log | head -5
grep -E "TESTS PASSED|TESTS FAILED|FAIL|SCRIPT ERROR|Parse Error" logs/unit.log | head -20
grep -E "\[hunt\].*(OK|FAIL|DONE)|SCRIPT ERROR|Parse Error|Failed to load" logs/ext_hunt_farm.log | head -30
