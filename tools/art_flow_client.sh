#!/usr/bin/env bash
# Friend side of the flow check, run INSIDE a queue slot: waits for this seat's host to really host, then joins.
cd "/e/rg-wt/art" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
for i in $(seq 1 240); do grep -q "\[net\] hosting" logs/flow_host.out 2>/dev/null && break; sleep 5; done
"$G" --headless --path . --log-file logs/flow_client.log -- --join 127.0.0.1:24624 --flow-test --name Flow --nosave --quit-after-sec 280 < /dev/null > logs/flow_client.out 2>&1
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { \$_.CommandLine -like '*--port 24624*--name Host*' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }" > /dev/null 2>&1
echo "[art-flow] done $(date +%H:%M): $(grep -h '\[flow\] DONE' logs/flow_client.out logs/flow_client.log 2>/dev/null | tail -1) | client error lines: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' logs/flow_client.out)"
# the same wait in line also covers the next picture checks (the host is stopped above, so only one copy runs)
bash tools/art_menus_slot.sh export m1600 m1280
