#!/usr/bin/env bash
# The two-player flow check of the helper rules, both copies through the PC's queue.
# Result: logs/flow_client.log must say "[flow] DONE fails=0".
cd "/e/rg-wt/art" || exit 1
# logs/skip_flow: another chain of this seat will run the flow check later (never two chains at once)
[ -f logs/skip_flow ] && { echo "[art-flow] skipped (logs/skip_flow)"; exit 0; }
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
SLOT="bash /e/rg-wt/gslot.sh art"
BAD='SCRIPT ERROR|ERROR|Parse Error|Failed to load'
mkdir -p logs
rm -f logs/flow_host.out logs/flow_client.out
$SLOT "$G" --headless --path . --log-file logs/flow_host.log -- --host --port 24624 --new --nosave --flow-test --name Host --quit-after-sec 900 < /dev/null > logs/flow_host.out 2>&1 &
# the friend joins only when the host really hosts (the host may wait in the queue and build for minutes)
until grep -q "\[net\] hosting" logs/flow_host.out 2>/dev/null; do sleep 3; done
$SLOT "$G" --headless --path . --log-file logs/flow_client.log -- --join 127.0.0.1:24624 --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/flow_client.out 2>&1
# the host has no more work once the friend is done: stop it (only this seat's host, port 24624) so the slot frees
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { \$_.CommandLine -like '*--port 24624*--name Host*' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }" > /dev/null 2>&1
wait
echo "[art-flow] done $(date +%H:%M): $(grep -h '\[flow\] DONE' logs/flow_client.out logs/flow_client.log 2>/dev/null | tail -1) | host error lines: $(grep -c -E "$BAD" logs/flow_host.out) client error lines: $(grep -c -E "$BAD" logs/flow_client.out)"
