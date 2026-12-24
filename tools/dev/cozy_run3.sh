#!/bin/bash
# Cozy seat: new-map door tour + unit tests + the new-map audit, in ONE queue slot (call through gslot.sh).
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
COZY_IMPORT=0 COZY_HEADLESS=1 COZY_UNIT=1 bash tools/dev/cozy_run.sh cozy_map4 --host --port 24672 --new --nosave --newmap --shot ext_cozy_map --quit-after-sec 480
"$G" --path . -- --host --port 24672 --new --nosave --newmap --shot mapaudit --low --window 0,0,960,540 --quit-after-sec 330 < /dev/null > logs/cozy_audit2.log 2>&1
grep -E "\[mapaudit\] NEW MAP|CozyWorld|HearthAndHome|SCRIPT ERROR" logs/cozy_audit2.log | head -20
