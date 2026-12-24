#!/bin/bash
# Hunt seat: queue a second two-player check while the first host still runs (long queue).
# Host 2 starts after the first host has finished; the friend joins after host 2 has cut its first line.
# Logs: logs/ext_hunt_host_host2.log, logs/ext_hunt_friend_friend2.log. Waits are by the clock.
cd "/e/rg-wt/hunt" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Y="${YARD---yard}"
hs="${1:-340}"; fs="${2:-320}"
rm -f logs/ext_hunt_host_host2.log logs/ext_hunt_friend_friend2.log
export G Y hs fs
bash /e/rg-wt/gslot.sh hunt bash -c '
  end=$((SECONDS + 900))
  while [ $SECONDS -lt $end ]; do
    grep -q "HOST DONE" logs/ext_hunt_host_host.log 2>/dev/null && break
    sleep 2
  done
  sleep 3
  exec "$G" --path . -- --host --port 24635 --new --nosave $Y --name Host --window 0,40,1280,720 --shot ext_hunt_host --quit-after-sec "$hs"
' < /dev/null > logs/ext_hunt_host_host2.log 2>&1 &
hp=$!
sleep 2
bash /e/rg-wt/gslot.sh hunt bash -c '
  end=$((SECONDS + 1500))
  while [ $SECONDS -lt $end ]; do
    grep -q "save and load keep the carcass\|HOST DONE" logs/ext_hunt_host_host2.log 2>/dev/null && break
    sleep 2
  done
  grep -q "\[net\] hosting" logs/ext_hunt_host_host2.log || { echo "[hunt_two] the host never hosted"; exit 3; }
  exec "$G" --path . -- --join 127.0.0.1:24635 --nosave $Y --name Mira --window 1290,40,1280,720 --shot ext_hunt_friend --quit-after-sec "$fs"
' < /dev/null > logs/ext_hunt_friend_friend2.log 2>&1
wait $hp
echo "[hunt_two_next] done"
