#!/bin/bash
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
for i in $(seq 1 900); do
  grep -q "\[net\] hosting" logs/cozy_beds_host.log 2>/dev/null && break
  sleep 1
done
"$G" --path . -- --window 640,0,1280,720 --join 127.0.0.1:24672 --nosave --yard --name Friend --shot ext_cozy_beds_friend --quit-after-sec 360 < /dev/null > logs/cozy_beds_friend.log 2>&1
echo "[beds] friend game: exit=$?" >> logs/beds_unit_exit.txt
