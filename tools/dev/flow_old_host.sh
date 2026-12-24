#!/bin/bash
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
"$G" --path . -- --window 0,0,1280,720 --host --port 24672 --new --nosave --oldstart --flow-test --name Host --quit-after-sec 330 < /dev/null > logs/flow_old_host.log 2>&1
echo "[flowold] host exit=$?" >> logs/flow_old_exit.txt
