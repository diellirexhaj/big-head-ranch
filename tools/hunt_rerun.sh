#!/bin/bash
# Hunt seat: in two queue slots, one after another:
#   slot H: the two-player check's host, the hare/boar/wild-dog pictures, the project's flow-test host (full world)
#   slot F: the late friend of the two-player check, then the flow-test client
# Waits for tools/hunt_batch.sh (logs/batch_done.flag) so at most two copies of the game run at once.
# Logs: logs/rerun_host.log, logs/rerun_friend.log, logs/ext_hunt_wild.log, logs/flow_host.log, logs/flow_client.log
cd "/e/rg-wt/hunt" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
rm -f logs/rerun_host.log logs/rerun_friend.log logs/ext_hunt_wild.log logs/flow_host.log logs/flow_client.log
export G
bash /e/rg-wt/gslot.sh hunt bash -c '
  end=$((SECONDS + 2400))
  while [ $SECONDS -lt $end ] && [ ! -f logs/batch_done.flag ]; do sleep 3; done
  "$G" --path . -- --host --port 24635 --new --nosave --yard --name Host --window 0,40,1280,720 --shot ext_hunt_host --quit-after-sec 400 < /dev/null > logs/rerun_host.log 2>&1
  "$G" --path . -- --host --port 24636 --new --nosave --yard --name Host --window 0,40,1280,720 --shot ext_hunt_wild --quit-after-sec 200 < /dev/null > logs/ext_hunt_wild.log 2>&1
  "$G" --headless --path . -- --host --port 24635 --new --nosave --flow-test --name Host --quit-after-sec 290 < /dev/null > logs/flow_host.log 2>&1
' < /dev/null > logs/rerun_slot_h.log 2>&1 &
hp=$!
sleep 2
bash /e/rg-wt/gslot.sh hunt bash -c '
  end=$((SECONDS + 3600))
  while [ $SECONDS -lt $end ]; do
    grep -q "save and load keep the carcass\|HOST DONE" logs/rerun_host.log 2>/dev/null && break
    sleep 2
  done
  if grep -q "\[net\] hosting" logs/rerun_host.log; then
    "$G" --path . -- --join 127.0.0.1:24635 --nosave --yard --name Mira --window 1290,40,1280,720 --shot ext_hunt_friend --quit-after-sec 380 < /dev/null > logs/rerun_friend.log 2>&1
  else
    echo "[hunt_rerun] the host never hosted" > logs/rerun_friend.log
  fi
  end=$((SECONDS + 1500))
  while [ $SECONDS -lt $end ]; do
    grep -q "\[net\] hosting" logs/flow_host.log 2>/dev/null && break
    sleep 2
  done
  exec "$G" --headless --path . -- --join 127.0.0.1:24635 --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/flow_client.log 2>&1
' < /dev/null > logs/rerun_slot_f.log 2>&1
wait $hp
echo "[hunt_rerun] done"
grep -hE "\[hunt\].*(FAIL|DONE)|SCRIPT ERROR|Parse Error|Failed to load" logs/rerun_host.log logs/rerun_friend.log
grep -hE "\[hunt\].*(OK|FAIL|DONE)|SCRIPT ERROR|Parse Error|Failed to load" logs/ext_hunt_wild.log
grep -h "\[flow\] DONE" logs/flow_client.log logs/flow_host.log
