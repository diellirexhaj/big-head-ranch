#!/usr/bin/env bash
# carint seat: the drive checks (tools/phys_check.gd, pptick: every car type) with cabins OFF and ON, one queue
# ticket, headless. The two logs must give the same numbers: the cabins never touch how a car drives.
#   bash tools/carint_drive.sh   -> logs/pptick_off.log, logs/pptick_on.log, and the diff of their [pp] lines
cd "$(dirname "$0")/.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
P=24625
bash /e/rg-wt/gslot.sh cars bash -c "
  BHR_CARINT_OFF=1 '$G' --headless --path . -- --host --port $P --new --nosave --yard --ticks 60 --shot vtyre_pptick --quit-after-sec 240 < /dev/null > logs/pptick_off.log 2>&1
  '$G' --headless --path . -- --host --port $P --new --nosave --yard --ticks 60 --shot vtyre_pptick --quit-after-sec 240 < /dev/null > logs/pptick_on.log 2>&1"
for f in logs/pptick_off.log logs/pptick_on.log; do
  echo "$f: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f) error lines, $(grep -c '\[pp\] tick' $f) check lines"
done
grep -a '\[pp\] tick' logs/pptick_off.log > logs/pptick_off.txt
grep -a '\[pp\] tick' logs/pptick_on.log > logs/pptick_on.txt
if diff -q logs/pptick_off.txt logs/pptick_on.txt > /dev/null; then echo "DRIVE CHECKS IDENTICAL ($(wc -l < logs/pptick_on.txt) lines)"; else echo "DRIVE CHECKS DIFFER:"; diff logs/pptick_off.txt logs/pptick_on.txt | head -20; fi
echo "drive done"
