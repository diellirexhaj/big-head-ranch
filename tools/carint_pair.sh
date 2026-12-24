#!/usr/bin/env bash
# carint seat: the two-PC check in the quick yard world (two queue tickets: host, then the friend who joins late).
# The host drives slow circles in the ranch pickup; the friend joins once the host is up, looks at the host's hands
# on the turned wheel from the street, then rides along as a passenger with the seat view on.
#   bash tools/carint_pair.sh        -> logs/carint_host.log, logs/carint_friend.log, shots/full/carint_net_*.png
cd "$(dirname "$0")/.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
P=24625
rm -f logs/carint_host.log logs/carint_friend.log
bash /e/rg-wt/gslot.sh cars "$G" --path . --window 0,0,1280,720 -- --host --port $P --new --nosave --yard --name Host --shot ext_carint_host --quit-after-sec 1300 < /dev/null > logs/carint_host.log 2>&1 &
for i in $(seq 1 1200); do
  grep -a -q "\[net\] hosting" logs/carint_host.log 2>/dev/null && break
  sleep 2
done
sleep 6
echo "host up $(date +%H:%M:%S)"
bash /e/rg-wt/gslot.sh cars "$G" --path . --window 640,0,1280,720 -- --join 127.0.0.1:$P --nosave --yard --name Friend --shot ext_carint_friend --quit-after-sec 300 < /dev/null > logs/carint_friend.log 2>&1
echo "friend done $(date +%H:%M:%S)"
wait
for f in logs/carint_host.log logs/carint_friend.log; do
  echo "$f: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f) error lines"
  grep -a -E "\[carint\] (HOST|FRIEND)" $f | tail -4
done
echo "pair done"
