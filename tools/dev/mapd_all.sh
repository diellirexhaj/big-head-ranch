#!/bin/bash
# mapd seat: the whole-region audit, headless, inside one queue slot (waits until the seat's import has finished).
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
until grep -q "import done" logs/slot1.log 2>/dev/null; do sleep 3; done
"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
echo "[mapd] unit tests: $(grep -c 'TESTS PASSED' logs/unit.log) passed lines, error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/unit.log)"
"$G" --headless --path . --log-file logs/mapd_all.log -- --host --port 24643 --new --nosave --newmap --shot mapd_all --quit-after-sec 400 < /dev/null > logs/mapd_all_out.log 2>&1
echo "[mapd] whole-region audit done $(date +%H:%M:%S), error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/mapd_all_out.log)"
