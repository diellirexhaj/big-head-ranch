#!/bin/bash
# mapd seat: the two-player flow test (host + friend), each copy through the queue; the friend starts when the
# host's log says it is hosting. Prints the friend's verdict line.
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
rm -f logs/flow_host.log logs/flow_client.log
bash /e/rg-wt/gslot.sh mapd "$G" --headless --path . --log-file logs/flow_host.log -- --host --port 24643 --new --nosave --newmap --flow-test --name Host --quit-after-sec 290 < /dev/null > logs/flow_host_out.log 2>&1 &
until grep -q "\[net\] hosting" logs/flow_host.log logs/flow_host_out.log 2>/dev/null || [ $SECONDS -gt 1500 ]; do sleep 3; done
echo "[mapd] host is up $(date +%H:%M:%S)"
bash /e/rg-wt/gslot.sh mapd "$G" --headless --path . --log-file logs/flow_client.log -- --join 127.0.0.1:24643 --newmap --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/flow_client_out.log 2>&1
wait
echo "[mapd] flow: $(grep -h '\[flow\] DONE' logs/flow_client.log logs/flow_client_out.log | head -1)"
echo "[mapd] error lines host $(grep -c -E 'SCRIPT ERROR|Parse Error' logs/flow_host_out.log), friend $(grep -c -E 'SCRIPT ERROR|Parse Error' logs/flow_client_out.log)"
