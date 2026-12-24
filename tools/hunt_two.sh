#!/bin/bash
# Hunt seat: the two-player check in windows (pictures), every start through the fair queue.
# usage: tools/hunt_two.sh [host_secs] [friend_secs]   (YARD="" for the full world)
# The friend queues right behind the host but joins only after the host has cut its first line (so it is a
# LATE joiner who must see a half-skinned carcass): its slot waits for that line in the host's log.
cd "/e/rg-wt/hunt" || exit 1
if [ -f logs/two_now.flag ]; then rm -f logs/two_now.flag; echo "[hunt_two] already queued by hunt_two_now.sh"; exit 0; fi
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Y="${YARD---yard}"
hs="${1:-340}"; fs="${2:-320}"
rm -f logs/ext_hunt_host_host.log logs/ext_hunt_friend_friend.log
tools/hunt_run.sh host ext_hunt_host "$hs" &
hp=$!
sleep 2
export G Y fs
bash /e/rg-wt/gslot.sh hunt bash -c '
  for i in $(seq 1 600); do
    grep -q "save and load keep the carcass\|HOST DONE" logs/ext_hunt_host_host.log 2>/dev/null && break
    sleep 1
  done
  grep -q "\[net\] hosting" logs/ext_hunt_host_host.log || { echo "[hunt_two] the host never hosted"; exit 3; }
  exec "$G" --path . -- --join 127.0.0.1:24635 --nosave $Y --name Mira --window 1290,40,1280,720 --shot ext_hunt_friend --quit-after-sec "$fs"
' < /dev/null > logs/ext_hunt_friend_friend.log 2>&1
wait $hp
echo "[hunt_two] done"
