#!/usr/bin/env bash
# carint seat: everything of one round in ONE batch on two queue tickets taken together (max 2 slots).
#   ticket A: import -> picture tour of every type (hands measured straight / half / full lock, riders' hips) and
#             the real path -> host of the two-PC cabin check
#   ticket B: waits for the import -> unit tests -> waits for the host -> the friend who joins late
#   bash tools/carint_final.sh   -> logs/final_*.log, logs/carint_host.log, logs/carint_friend.log
cd "$(dirname "$0")/.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
P=24625
rm -f logs/final_imported.flag logs/carint_host.log logs/carint_friend.log logs/final_*.log
bash /e/rg-wt/gslot.sh cars bash -c "
  '$G' --headless --path . --import < /dev/null > logs/final_import.log 2>&1
  touch logs/final_imported.flag
  '$G' --path . -- --host --port $P --new --nosave --yard --shot ext_carint_+play --quit-after-sec 420 < /dev/null > logs/final_tour.log 2>&1
  '$G' --path . --window 0,0,1280,720 -- --host --port $P --new --nosave --yard --name Host --shot ext_carint_host --quit-after-sec 300 < /dev/null > logs/carint_host.log 2>&1" &
sleep 1
bash /e/rg-wt/gslot.sh cars bash -c "
  for i in \$(seq 1 300); do [ -f logs/final_imported.flag ] && break; sleep 2; done
  '$G' --headless --path . res://tests/test_runner.tscn < /dev/null > logs/final_unit.log 2>&1
  for i in \$(seq 1 450); do grep -a -q -F '[net] hosting' logs/carint_host.log 2>/dev/null && break; sleep 2; done
  sleep 10
  '$G' --path . --window 640,0,1280,720 -- --join 127.0.0.1:$P --nosave --yard --name Friend --shot ext_carint_friend --quit-after-sec 240 < /dev/null > logs/carint_friend.log 2>&1"
wait
for f in logs/final_import.log logs/final_tour.log logs/final_unit.log logs/carint_host.log logs/carint_friend.log; do
  echo "$f: $(grep -a -c -E 'SCRIPT ERROR|Parse Error|Failed to load' $f) script errors, $(grep -a -c -E 'ERROR' $f) ERROR lines"
done
grep -a -E "TESTS (PASSED|FAILED)" logs/final_unit.log
grep -a -E "hands off the rim|hips at|rest pitch" logs/final_tour.log | cut -c1-200
grep -a -E "\[carint\] (play|HOST (seated|END)|FRIEND)" logs/final_tour.log logs/carint_host.log logs/carint_friend.log | cut -c1-240
echo "final done $(date +%H:%M:%S)"
