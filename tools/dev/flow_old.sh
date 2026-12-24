#!/bin/bash
# The 60-step two-player flow on today's ranch start (--oldstart), both tickets side by side.
cd "$(dirname "$0")/../.."
mkdir -p logs
rm -f logs/flow_old_host.log logs/flow_old_client.log logs/flow_old_exit.txt
bash /e/rg-wt/gslot.sh interiors bash tools/dev/flow_old_host.sh < /dev/null &
HP=$!
sleep 2
bash /e/rg-wt/gslot.sh interiors bash tools/dev/flow_old_friend.sh < /dev/null
wait $HP
cat logs/flow_old_exit.txt
grep -E "\[flow\] (FAIL|DONE)|\(setting down|SCRIPT ERROR" logs/flow_old_client.log | head -40
