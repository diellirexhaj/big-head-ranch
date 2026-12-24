#!/bin/bash
# Haul seat: the tour on a throw-away branch with the farm seat merged in (animals led on the rope into the
# trailer by the farm's own requests). Call through gslot AFTER `git checkout tmp/haul-int` (see report);
# it switches the seat back to full/haul and imports again at the end.
cd "/e/rg-wt/haul" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
"$G" --headless --path . --import < /dev/null > logs/int_import.log 2>&1
echo "== import errors"; grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/int_import.log | head -20
"$G" --path . --log-file logs/int_tour.log -- --host --port 24636 --new --nosave --yard --name Host --window 0,0,1280,720 \
  --shot ext_haul --quit-after-sec 240 < /dev/null > logs/int_tour.out 2>&1
echo "== tour"; grep -E "\[haul\]" logs/int_tour.log | tail -80
echo "== tour errors"; grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR" logs/int_tour.log | head -30
mkdir -p shots/full/int
for f in shots/full/haul_*.png; do cp "$f" shots/full/int/; done
git checkout -q full/haul && echo "back on $(git branch --show-current)"
"$G" --headless --path . --import < /dev/null > logs/int_import2.log 2>&1
echo "== import back errors"; grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/int_import2.log | head -10
