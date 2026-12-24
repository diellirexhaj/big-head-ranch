#!/bin/bash
# The two-player flow test (HELPER_RULES_4) on the new map: host and friend, each through the fair queue, the
# friend started only when the host's log says it is hosting.   bash tools/dev/map_flow.sh [extra flags, e.g. --newmap]
cd "/c/rg-wt/places" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
X="$*"
rm -f logs/places_flow_host.log logs/places_flow_client.log
bash /e/rg-wt/gslot.sh places bash -c "\"$G\" --headless --path . --import < /dev/null > logs/import_flow.log 2>&1; \"$G\" --headless --path . --log-file logs/places_flow_host.log -- --host --port 24671 --new --nosave --flow-test --name Host $X --quit-after-sec 290 < /dev/null" > logs/places_flow_host.out 2>&1 &
hp=$!
sleep 2
# the friend takes its place in the queue at once but starts the game only when the host says it is hosting
bash /e/rg-wt/gslot.sh places bash -c "for i in \$(seq 300); do grep -q 'hosting (enet)' logs/places_flow_host.out 2>/dev/null && break; sleep 2; done; echo host is up \$(date +%H:%M:%S); \"$G\" --headless --path . -- --join 127.0.0.1:24671 --flow-test --name Flow --nosave $X --quit-after-sec 280 < /dev/null" > logs/places_flow_client.out 2>&1
wait $hp
echo "flow done $(date +%H:%M:%S)"
grep -E "\[flow\] (DONE|FAIL|fail)" logs/places_flow_client.out logs/places_flow_host.out | head -40
echo "error lines: host $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/places_flow_host.out), friend $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/places_flow_client.out)"
grep -E "SCRIPT ERROR|Parse Error|Failed to load" -A2 logs/places_flow_host.out logs/places_flow_client.out | head -30
