#!/usr/bin/env bash
# Runs INSIDE one queue slot: import, unit tests, then the world-label tour (shots/full/art_lbl_*.png).
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
"$G" --headless --path . --import < /dev/null > logs/labels_import.log 2>&1
echo "[slot] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/labels_import.log)"
"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/tests.out 2>&1
echo "[slot] tests: $(grep -a -E 'TESTS PASSED|TESTS FAILED' logs/tests.out | tail -1) error lines: $(grep -a -c -E "$BAD" logs/tests.out)"
rm -f shots/full/art_lbl_*.png
"$G" --path . --log-file logs/labels.log -- --host --port 24623 --new --nosave --window 0,40,1600,900 --shot ext_art_labels --quit-after-sec 200 < /dev/null > logs/labels.out 2>&1
echo "[slot] labels done $(date +%H:%M), error lines: $(grep -a -c -E "$BAD" logs/labels.out), pictures: $(ls shots/full/art_lbl_*.png 2>/dev/null | wc -l)"
grep -a "\[artlbl\] [0-9]" logs/labels.out | head -2
