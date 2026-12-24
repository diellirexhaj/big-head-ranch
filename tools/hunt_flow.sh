#!/bin/bash
# Hunt seat: the project's two-player flow test (full world), host and client through the fair queue.
# The client's slot waits for "[net] hosting" in the host's log before it joins.
cd "/e/rg-wt/hunt" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
rm -f logs/flow_host.log logs/flow_client.log
bash /e/rg-wt/gslot.sh hunt "$G" --headless --path . -- --host --port 24635 --new --nosave --flow-test --name Host --quit-after-sec 290 < /dev/null > logs/flow_host.log 2>&1 &
hp=$!
sleep 2
export G
bash /e/rg-wt/gslot.sh hunt bash -c '
  for i in $(seq 1 900); do
    grep -q "\[net\] hosting" logs/flow_host.log 2>/dev/null && break
    sleep 1
  done
  exec "$G" --headless --path . -- --join 127.0.0.1:24635 --flow-test --name Flow --nosave --quit-after-sec 280
' < /dev/null > logs/flow_client.log 2>&1
wait $hp
grep -h "\[flow\] DONE" logs/flow_client.log logs/flow_host.log
echo "[hunt_flow] done"
