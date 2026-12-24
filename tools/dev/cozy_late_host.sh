#!/bin/bash
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
"$G" --headless --path . --import < /dev/null > logs/cozy_late_import.log 2>&1
"$G" --path . -- --window 0,0,1280,720 --host --port 24672 --new --nosave --newmap --flow-test --name Host --shot ext_cozy_late --quit-after-sec 600 < /dev/null > logs/cozy_late_host.log 2>&1
