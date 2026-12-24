#!/bin/bash
# Farm seat, once after the move to the SSD: ONE ticket imports, then runs the unit tests, the played tours
# (hens + big animals) and the save check; two more tickets run every two-copy check once the import is done.
cd /e/rg-wt/farm || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
rm -f logs/import_done
bash /e/rg-wt/gslot.sh farm bash -c "'$G' --headless --path . --import < /dev/null > logs/import3.log 2>&1; touch logs/import_done; bash tools/farm_batch.sh unit all save" < /dev/null > logs/after_batch.log 2>&1 &
sleep 3
bash tools/farm_pairs.sh > logs/chk_pairs.txt 2>&1
wait
grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/import3.log | head -5
grep -E "TESTS PASSED|TESTS FAILED|FAIL" logs/unit.log | head -20
for f in all save; do grep -E "\[farm\] (FAIL|HENS DONE)" logs/$f.log; echo "$f passes: $(grep -c '\[farm\] PASS' logs/$f.log)  errors: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' logs/$f.log)"; done
cat logs/chk_pairs.txt
