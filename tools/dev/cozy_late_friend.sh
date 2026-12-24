#!/bin/bash
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
for i in $(seq 1 900); do
  grep -q "\[cozy\] LATE inside\|\[cozy\] DONE" logs/cozy_late_host.log 2>/dev/null && break
  sleep 1
done
"$G" --path . -- --window 640,0,1280,720 --join 127.0.0.1:24672 --newmap --flow-test --name Flow --nosave --quit-after-sec 400 < /dev/null > logs/cozy_late_friend.log 2>&1
