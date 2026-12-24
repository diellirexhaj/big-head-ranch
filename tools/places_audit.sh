#!/bin/bash
# Places seat: import, unit tests and the new-map audit in ONE queue slot. Logs: logs/import_a.log, logs/unit.log, logs/audit.log
cd "/c/rg-wt/places" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
mkdir -p logs
bash /e/rg-wt/gslot.sh places bash -c "\"$G\" --headless --path . --import < /dev/null > logs/import_a.log 2>&1; \"$G\" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1; \"$G\" --headless --path . -- --host --port 24671 --new --nosave --newmap --shot mapaudit --quit-after-sec 600 < /dev/null > logs/audit.log 2>&1"
echo "unit: $(grep -E 'TESTS PASSED|TESTS FAILED' logs/unit.log)"; grep -E "^FAIL" logs/unit.log | head
grep -E "\[mapaudit\] (ruins|mansion|wolfridge|NEW MAP|not judged)" logs/audit.log | head
grep -E "\[mapaudit\]   (ruins|mansion)" logs/audit.log | head -40
for f in logs/unit.log logs/audit.log; do echo "$f errors: $(grep -cE 'SCRIPT ERROR|Parse Error|Failed to load' $f)"; done
