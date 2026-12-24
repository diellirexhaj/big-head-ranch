#!/usr/bin/env bash
# Runs INSIDE one queue slot: import, then the final art/UI review tour at 1920x1080 (shots/full/art_rev_*.png).
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
"$G" --headless --path . --import < /dev/null > logs/review_import.log 2>&1
echo "[slot] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/review_import.log)"
t0=$(date +%s)
"$G" --path . --log-file logs/review.log -- --host --port 24623 --new --nosave --window 0,0,1920,1080 --shot ext_art_review --quit-after-sec 300 < /dev/null > logs/review.out 2>&1
echo "[slot] review done $(date +%H:%M) in $(( $(date +%s) - t0 )) s, error lines: $(grep -c -E "$BAD" logs/review.out), pictures: $(ls shots/full/art_rev_*.png 2>/dev/null | wc -l)"
grep -E "\[artrev\] (skip|car|plane)" logs/review.out | head -8
