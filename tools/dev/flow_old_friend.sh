#!/bin/bash
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
for i in $(seq 1 900); do
  grep -q "\[net\] hosting" logs/flow_old_host.log 2>/dev/null && break
  sleep 1
done
"$G" --path . -- --window 640,0,1280,720 --join 127.0.0.1:24672 --flow-test --name Flow --nosave --quit-after-sec 320 < /dev/null > logs/flow_old_client.log 2>&1
echo "[flowold] client exit=$?" >> logs/flow_old_exit.txt
