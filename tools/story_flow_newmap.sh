#!/bin/bash
# The two-player flow test of the run-down start on the NEW map (host and friend both -- --newmap).
# Logs: logs/rdflow_nm_host.log, logs/rdflow_nm_client.log. WAIT_FOR=<report>: start only once it says CHECKS DONE.
cd "/e/rg-wt/story" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
PORT=24633
BAD="SCRIPT ERROR|ERROR|Parse Error|Failed to load"
q() { bash /e/rg-wt/gslot.sh story "$@"; }
rm -f logs/rdflow_nm_host.log logs/rdflow_nm_client.log
q bash -c "for i in \$(seq 1 450); do [ -z \"$WAIT_FOR\" ] || grep -q 'CHECKS DONE' \"$WAIT_FOR\" 2>/dev/null && break; sleep 2; done; \"$G\" --headless --path . -- --host --port $PORT --new --nosave --rundown --newmap --flow-test --name Host --quit-after-sec 900 < /dev/null > logs/rdflow_nm_host.log 2>&1 & HP=\$!; for i in \$(seq 1 450); do grep -q '\[flow\] DONE' logs/rdflow_nm_client.log 2>/dev/null && break; kill -0 \$HP 2>/dev/null || break; sleep 2; done; sleep 4; kill \$HP 2>/dev/null; wait \$HP 2>/dev/null" &
sleep 3
q bash -c "for i in \$(seq 1 600); do grep -q 'hosting (enet)' logs/rdflow_nm_host.log 2>/dev/null && break; sleep 2; done; sleep 5; \"$G\" --headless --path . -- --join 127.0.0.1:$PORT --newmap --flow-test --name Flow --nosave --quit-after-sec 600 < /dev/null > logs/rdflow_nm_client.log 2>&1"
wait
grep -E "\[flow\] (DONE|FAIL|NOTE)" logs/rdflow_nm_client.log | tail -20
echo "passes: $(grep -c "\[flow\] PASS" logs/rdflow_nm_client.log)  stand-ins on the host: $(grep -c "STAND-IN" logs/rdflow_nm_host.log)"
echo "error lines: host $(grep -c -E "$BAD" logs/rdflow_nm_host.log) client $(grep -c -E "$BAD" logs/rdflow_nm_client.log)"; grep -E "$BAD" -A 3 logs/rdflow_nm_host.log logs/rdflow_nm_client.log | grep -v "leaked at exit\|Unreferenced static string" | head -30
echo "CHECKS DONE"
