#!/bin/bash
# Haul seat: the game's own two-player flow test (full world, headless) through the queue -> [flow] DONE fails=0.
# The host and the friend are queued one right after the other; the friend waits inside its slot for "[net] hosting".
# The host's slot imports first (after a branch switch) and runs the unit tests after the flow.
cd /e/rg-wt/haul || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Q="bash /e/rg-wt/gslot.sh haul"
H=logs/flow_host.log; F=logs/flow_client.log
rm -f $H $F
cat > logs/flow_host.sh <<EOS
cd "/e/rg-wt/haul"
"$G" --headless --path . --import < /dev/null > logs/flow_import.log 2>&1
"$G" --headless --path . -- --host --port 24636 --new --nosave --oldstart --flow-test --name Host --quit-after-sec 330 < /dev/null > $H 2>&1
"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit_main.log 2>&1
EOS
$Q bash logs/flow_host.sh < /dev/null > logs/flow_host.out 2>&1 &
sleep 3
$Q bash -c "for i in \$(seq 1 900); do grep -q '\[net\] hosting' $H 2>/dev/null && break; sleep 2; done; sleep 12; '$G' --headless --path . -- --join 127.0.0.1:24636 --flow-test --name Flow --nosave --quit-after-sec 320" < /dev/null > $F 2>&1
wait
echo "== flow"; grep -E "\[flow\] (DONE|FAIL|debug)" $F | tail -30
echo "== unit"; grep -E "TESTS PASSED|TESTS FAILED|FAIL" logs/unit_main.log | head -10
echo "== errors"; grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR" $H $F logs/flow_import.log | head -20
