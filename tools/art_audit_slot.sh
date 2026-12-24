#!/usr/bin/env bash
# Runs INSIDE one queue slot: import, the place-sign tour (pictures first), then the new-map audit (PlaceSigns line).
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
"$G" --headless --path . --import < /dev/null > logs/psign_import.log 2>&1
echo "[slot] import done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/psign_import.log)"
rm -f shots/full/art_psign_*.png
"$G" --path . --log-file logs/psign.log -- --host --port 24623 --new --nosave --window 0,40,1600,900 --shot ext_art_placesigns --quit-after-sec 240 < /dev/null > logs/psign.out 2>&1
echo "[slot] psign done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/psign.out), pictures: $(ls shots/full/art_psign_*.png 2>/dev/null | wc -l)"
grep -E "\[placesigns\]" logs/psign.out | head -8
"$G" --path . --log-file logs/mapaudit.log -- --host --port 24623 --new --nosave --low --window 0,40,1280,720 --shot mapaudit --quit-after-sec 300 < /dev/null > logs/mapaudit.out 2>&1
echo "[slot] mapaudit done $(date +%H:%M), error lines: $(grep -c -E "$BAD" logs/mapaudit.out)"
grep -E "PlaceSigns|NEW MAP:" logs/mapaudit.out | head -5
