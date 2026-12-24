#!/usr/bin/env bash
# Runs INSIDE one queue slot: the place-sign tour on the new map (shots/full/art_psign_*.png).
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
rm -f shots/full/art_psign_*.png
"$G" --headless --path . --import < /dev/null > logs/psign_import.log 2>&1
echo "[slot] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/psign_import.log)"
"$G" --path . res://tools/art_psign_lab.tscn < /dev/null > logs/psign_lab.out 2>&1
echo "[slot] psign lab done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/psign_lab.out), pictures: $(ls shots/full/art_psign_lab_*.png 2>/dev/null | wc -l)"
"$G" --path . --log-file logs/psign.log -- --host --port 24623 --new --nosave --newmap --window 0,40,1600,900 --shot ext_art_placesigns --quit-after-sec 240 < /dev/null > logs/psign.out 2>&1
echo "[slot] psign done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/psign.out), pictures: $(ls shots/full/art_psign_*.png 2>/dev/null | wc -l)"
