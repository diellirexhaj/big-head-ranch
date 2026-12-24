#!/bin/bash
# Cozy seat two-PC check in the yard: host furnishes the cabin, the friend sits, switches the lamp, buys a bench
# and places it. Both queue tickets are taken at once (side by side in the queue); the friend's copy waits inside
# its slot until the host says "[net] hosting".
# usage: bash tools/dev/cozy_duo.sh
cd "$(dirname "$0")/../.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
PORT=24672
mkdir -p logs
rm -f logs/cozy_duo_host.log logs/cozy_duo_friend.log
bash /e/rg-wt/gslot.sh interiors "$G" --path . -- --window 0,0,1280,720 --host --port $PORT --new --nosave --yard --rundown --name Host --shot ext_cozy_duo --quit-after-sec 420 < /dev/null > logs/cozy_duo_host.log 2>&1 &
HP=$!
sleep 2
bash /e/rg-wt/gslot.sh interiors bash tools/dev/cozy_friend.sh < /dev/null
wait $HP
echo "== host"; grep -E "\[cozy\]|SCRIPT ERROR|Parse Error|Failed to load" logs/cozy_duo_host.log | head -60
echo "== friend"; grep -E "\[cozy\]|SCRIPT ERROR|Parse Error|Failed to load" logs/cozy_duo_friend.log | head -60
