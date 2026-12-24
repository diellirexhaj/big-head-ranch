#!/bin/bash
# Hunt seat: ONE batch in two queue slots (never more than two copies of the game at once).
#   slot H: import, farm butchering (yard), two-player host (yard), flow-test host (--newmap, full world),
#           the new-map area check (--newmap --shot ext_hunt_map)
#   slot F: the late friend of the two-player check, then the flow-test client (--newmap)
# Logs in logs/: b2_import, b2_farm, b2_host, b2_friend, b2_flow_host, b2_flow_client, b2_map (.log)
cd /c || exit 1
S=/e/rg-wt/hunt
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
rm -f $S/logs/b2_*.log $S/logs/b2_import_ok.flag
export G S
bash /e/rg-wt/gslot.sh hunt bash -c '
  cd "$S" || exit 1
  "$G" --headless --path . --import < /dev/null > logs/b2_import.log 2>&1
  touch logs/b2_import_ok.flag
  "$G" --path . -- --host --port 24636 --new --nosave --yard --name Host --window 0,40,1280,720 --shot ext_hunt_farm --quit-after-sec 170 < /dev/null > logs/b2_farm.log 2>&1
  "$G" --path . -- --host --port 24635 --new --nosave --yard --name Host --window 0,40,1280,720 --shot ext_hunt_host --quit-after-sec 400 < /dev/null > logs/b2_host.log 2>&1
  "$G" --headless --path . -- --host --port 24635 --new --nosave --flow-test --newmap --name Host --quit-after-sec 300 < /dev/null > logs/b2_flow_host.log 2>&1
  "$G" --path . -- --host --port 24636 --new --nosave --newmap --name Host --window 0,40,1280,720 --shot ext_hunt_map --quit-after-sec 240 < /dev/null > logs/b2_map.log 2>&1
' < /dev/null > $S/logs/b2_slot_h.txt 2>&1 &
hp=$!
sleep 2
bash /e/rg-wt/gslot.sh hunt bash -c '
  cd "$S" || exit 1
  end=$((SECONDS + 1500))
  while [ $SECONDS -lt $end ]; do
    [ -f logs/b2_import_ok.flag ] && grep -q "save and load keep the carcass\|HOST DONE" logs/b2_host.log 2>/dev/null && break
    sleep 2
  done
  if grep -q "\[net\] hosting" logs/b2_host.log 2>/dev/null; then
    "$G" --path . -- --join 127.0.0.1:24635 --nosave --yard --name Mira --window 1290,40,1280,720 --shot ext_hunt_friend --quit-after-sec 380 < /dev/null > logs/b2_friend.log 2>&1
  fi
  end=$((SECONDS + 1500))
  while [ $SECONDS -lt $end ]; do
    grep -q "\[net\] hosting" logs/b2_flow_host.log 2>/dev/null && break
    sleep 2
  done
  exec "$G" --headless --path . -- --join 127.0.0.1:24635 --flow-test --newmap --name Flow --nosave --quit-after-sec 290 < /dev/null > logs/b2_flow_client.log 2>&1
' < /dev/null > $S/logs/b2_slot_f.txt 2>&1
wait $hp
echo "[hunt_batch2] done"
