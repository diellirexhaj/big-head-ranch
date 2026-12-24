#!/bin/bash
# Hunt seat: queue the two-player check NOW while an import is still in line (one-off for a long queue).
# usage: tools/hunt_two_now.sh <file that says "[hunt_run] import done" when the import is over> [host_secs] [friend_secs]
cd "/e/rg-wt/hunt" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Y="${YARD---yard}"
done_file="$1"; hs="${2:-340}"; fs="${3:-320}"
touch logs/two_now.flag
rm -f logs/ext_hunt_host_host.log logs/ext_hunt_friend_friend.log
export G Y hs fs done_file
bash /e/rg-wt/gslot.sh hunt bash -c '
  until grep -Eq "import +done" "$done_file" 2>/dev/null; do sleep 2; done
  exec "$G" --path . -- --host --port 24635 --new --nosave $Y --name Host --window 0,40,1280,720 --shot ext_hunt_host --quit-after-sec "$hs"
' < /dev/null > logs/ext_hunt_host_host.log 2>&1 &
hp=$!
sleep 2
bash /e/rg-wt/gslot.sh hunt bash -c '
  for i in $(seq 1 900); do
    grep -q "save and load keep the carcass\|HOST DONE" logs/ext_hunt_host_host.log 2>/dev/null && break
    sleep 1
  done
  grep -q "\[net\] hosting" logs/ext_hunt_host_host.log || { echo "[hunt_two] the host never hosted"; exit 3; }
  exec "$G" --path . -- --join 127.0.0.1:24635 --nosave $Y --name Mira --window 1290,40,1280,720 --shot ext_hunt_friend --quit-after-sec "$fs"
' < /dev/null > logs/ext_hunt_friend_friend.log 2>&1
wait $hp
echo "[hunt_two_now] done"
