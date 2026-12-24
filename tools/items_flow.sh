#!/bin/bash
# Items seat: the two-player flow test (normal world), both copies through the fair queue.
# The friend starts only when the host's log says "[net] hosting (enet)".
# WAIT_FOR=<log file>: the host starts only once that log says "DONE fails" (this seat's own earlier run is over,
# so the seat never runs three copies at once).
cd /e/rg-wt/items || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
PORT=24631
mkdir -p logs
rm -f logs/flow_host.out logs/flow_client.out
{
  echo '#!/bin/bash'
  echo 'cd /e/rg-wt/items'
  if [ -n "$WAIT_FOR" ]; then
    echo "for i in \$(seq 1 600); do grep -q 'DONE fails\|SHOT FAIL' '$WAIT_FOR' 2>/dev/null && break; sleep 1; done"
  fi
  echo "exec '$G' --headless --path . -- --host --port $PORT --new --nosave --flow-test --name Host --quit-after-sec 560 $* < /dev/null"
} > logs/_flow_host.sh
bash /e/rg-wt/gslot.sh items bash logs/_flow_host.sh > logs/flow_host.out 2>&1 &
{
  echo '#!/bin/bash'
  echo 'cd /e/rg-wt/items'
  echo "for i in \$(seq 1 900); do grep -q '\[net\] hosting (enet)' logs/flow_host.out 2>/dev/null && break; sleep 1; done"
  echo "grep -q '\[net\] hosting (enet)' logs/flow_host.out || { echo '[flow] CLIENT NOT STARTED: host never hosted'; exit 1; }"
  echo "exec '$G' --headless --path . -- --join 127.0.0.1:$PORT --flow-test --name Flow --nosave --quit-after-sec 480 $* < /dev/null"
} > logs/_flow_client.sh
sleep 3
bash /e/rg-wt/gslot.sh items bash logs/_flow_client.sh > logs/flow_client.out 2>&1
wait
echo "=== client"
grep -E "\[flow\]" logs/flow_client.out | grep -E "FAIL|DONE|NOT" | head -30
echo "=== error lines"
grep -n -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" logs/flow_host.out logs/flow_client.out | cut -c1-240 | head -30
echo "=== end"
