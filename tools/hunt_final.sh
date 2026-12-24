#!/bin/bash
# Hunt seat: the final checks in two queue slots (never more than two copies of the game at once).
#   slot H: import, unit tests, farm butchering pictures, the two-player host, the hare/boar/dog pictures
#   slot F: waits for the host's first knife line, then the late friend
# Logs: logs/import.log, logs/unit.log, logs/ext_hunt_farm.log, logs/rerun_host.log, logs/rerun_friend.log,
#       logs/ext_hunt_wild.log
cd "/e/rg-wt/hunt" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
rm -f logs/rerun_host.log logs/rerun_friend.log logs/ext_hunt_wild.log logs/ext_hunt_farm.log logs/final_import_ok.flag
export G
bash /e/rg-wt/gslot.sh hunt bash -c '
  "$G" --headless --path . --import < /dev/null > logs/import.log 2>&1
  touch logs/final_import_ok.flag
  "$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
  "$G" --path . -- --host --port 24636 --new --nosave --yard --name Host --window 0,40,1280,720 --shot ext_hunt_farm --quit-after-sec 170 < /dev/null > logs/ext_hunt_farm.log 2>&1
  "$G" --path . -- --host --port 24635 --new --nosave --yard --name Host --window 0,40,1280,720 --shot ext_hunt_host --quit-after-sec 400 < /dev/null > logs/rerun_host.log 2>&1
  "$G" --path . -- --host --port 24636 --new --nosave --yard --name Host --window 0,40,1280,720 --shot ext_hunt_wild --quit-after-sec 200 < /dev/null > logs/ext_hunt_wild.log 2>&1
' < /dev/null > logs/final_slot_h.log 2>&1 &
hp=$!
sleep 2
bash /e/rg-wt/gslot.sh hunt bash -c '
  end=$((SECONDS + 3000))
  while [ $SECONDS -lt $end ]; do
    grep -q "save and load keep the carcass\|HOST DONE" logs/rerun_host.log 2>/dev/null && break
    sleep 2
  done
  if grep -q "\[net\] hosting" logs/rerun_host.log; then
    exec "$G" --path . -- --join 127.0.0.1:24635 --nosave --yard --name Mira --window 1290,40,1280,720 --shot ext_hunt_friend --quit-after-sec 380 < /dev/null > logs/rerun_friend.log 2>&1
  fi
  echo "[hunt_final] the host never hosted" > logs/rerun_friend.log
' < /dev/null > logs/final_slot_f.log 2>&1
wait $hp
echo "[hunt_final] done"
grep -E "SCRIPT ERROR|Parse Error|Failed to load" logs/import.log | head -3
grep -E "TESTS PASSED|TESTS FAILED|SCRIPT ERROR|Parse Error" logs/unit.log | head -5
grep -hE "\[hunt\].*(FAIL|DONE)|SCRIPT ERROR|Parse Error|Failed to load" logs/ext_hunt_farm.log logs/rerun_host.log logs/rerun_friend.log logs/ext_hunt_wild.log
