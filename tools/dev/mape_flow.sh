#!/bin/bash
# The two-player flow test (HELPER_RULES_4) on my port 24644, host and friend each through the queue, the friend
# started only when the host says it is hosting.   bash tools/dev/mape_flow.sh [extra flags, e.g. --newmap]
cd "/e/rg-wt/mape" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
X="$*"
rm -f logs/mape_flow_host.out logs/mape_flow_client.out
bash /e/rg-wt/gslot.sh mape "$G" --headless --path . -- --host --port 24644 --new --nosave --flow-test --name Host $X --quit-after-sec 290 < /dev/null > logs/mape_flow_host.out 2>&1 &
hp=$!
sleep 2
bash /e/rg-wt/gslot.sh mape bash -c "for i in \$(seq 300); do grep -q 'hosting (enet)' logs/mape_flow_host.out 2>/dev/null && break; sleep 2; done; echo host is up \$(date +%H:%M:%S); \"$G\" --headless --path . -- --join 127.0.0.1:24644 --flow-test --name Flow --nosave $X --quit-after-sec 280 < /dev/null" > logs/mape_flow_client.out 2>&1
wait $hp
echo "flow done $(date +%H:%M:%S)"
grep -E "\[flow\] (DONE|FAIL|fail)" logs/mape_flow_client.out logs/mape_flow_host.out | head -40
echo "error lines: host $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/mape_flow_host.out), friend $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/mape_flow_client.out)"
grep -E "SCRIPT ERROR|Parse Error|Failed to load" -A2 logs/mape_flow_host.out logs/mape_flow_client.out | head -30
