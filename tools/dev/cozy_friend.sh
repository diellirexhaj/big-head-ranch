#!/bin/bash
# The friend's copy of tools/dev/cozy_duo.sh (runs inside its own queue slot): waits for the host, then joins.
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
for i in $(seq 1 900); do
  grep -q "\[net\] hosting" logs/cozy_duo_host.log 2>/dev/null && break
  sleep 1
done
"$G" --path . -- --window 640,0,1280,720 --join 127.0.0.1:24672 --nosave --yard --name Friend --shot ext_cozy_friend --quit-after-sec 330 < /dev/null > logs/cozy_duo_friend.log 2>&1
