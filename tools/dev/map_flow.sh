#!/bin/bash
# The two-player flow test (HELPER_RULES_4) on the new map: host and friend, each through the fair queue, the
# friend started only when the host's log says it is hosting.   bash tools/dev/map_flow.sh [extra flags, e.g. --newmap]
cd "$(dirname "$0")/../.." || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
X="$*"
rm -f logs/map_flow_host.log logs/map_flow_client.log
# the host starts its game only when no other run of this seat holds a slot, so the friend can get one at once
bash /e/rg-wt/gslot.sh map bash -c "while [ \$(ls /e/rg-wt/_slots/held | grep -c _map_) -gt 1 ]; do sleep 3; done; \"$G\" --headless --path . --log-file logs/map_flow_host.log -- --host --port 24621 --new --nosave --flow-test --name Host $X --quit-after-sec 290 < /dev/null" > logs/map_flow_host.out 2>&1 &
hp=$!
sleep 2
# the friend takes its place in the queue at once but starts the game only when the host says it is hosting
bash /e/rg-wt/gslot.sh map bash -c "for i in \$(seq 300); do grep -q 'hosting (enet)' logs/map_flow_host.out 2>/dev/null && break; sleep 2; done; echo host is up \$(date +%H:%M:%S); \"$G\" --headless --path . -- --join 127.0.0.1:24621 --flow-test --name Flow --nosave $X --quit-after-sec 280 < /dev/null" > logs/map_flow_client.out 2>&1
wait $hp
echo "flow done $(date +%H:%M:%S)"
grep -E "\[flow\] (DONE|FAIL|fail)" logs/map_flow_client.out logs/map_flow_host.out | head -40
echo "error lines: host $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/map_flow_host.out), friend $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/map_flow_client.out)"
grep -E "SCRIPT ERROR|Parse Error|Failed to load" -A2 logs/map_flow_host.out logs/map_flow_client.out | head -30
