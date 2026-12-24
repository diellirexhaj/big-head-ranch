#!/bin/bash
# Farm seat: ALL two-copy checks in two queue tickets. The host ticket runs, one after the other: the hens
# host, the big-animals host, the flow-test host; the friend ticket (queued right behind) runs the matching
# friends, each waiting inside its slot for its host's ready line. Every copy ends itself when its tour is done.
# usage: tools/farm_pairs.sh            (results at the end; logs/duo_*.log, logs/duob_*.log, logs/flow_*.log)
cd /e/rg-wt/farm || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Q="bash /e/rg-wt/gslot.sh farm"
for f in logs/duo_host.log logs/duo_friend.log logs/duob_host.log logs/duob_friend.log logs/flow_host.log logs/flow_client.log; do : > $f; done
MARK="for i in \$(seq 1 300); do [ -f logs/import_done ] && break; sleep 2; done;"     # (after a move: the import runs first)
HOST="$MARK '$G' --headless --path . -- --host --port 24635 --new --nosave --yard --shot ext_farm_hens_host --name Host --farm-quit --quit-after-sec 1300 < /dev/null > logs/duo_host.log 2>&1;
'$G' --headless --path . -- --host --port 24635 --new --nosave --yard --shot ext_farm_big_host --name Host --farm-quit --quit-after-sec 600 < /dev/null > logs/duob_host.log 2>&1;
'$G' --headless --path . -- --host --port 24635 --new --nosave --flow-test --name Host --quit-after-sec 420 < /dev/null > logs/flow_host.log 2>&1"
FRIEND="$MARK w() { for i in \$(seq 1 700); do grep -q \"\$2\" \$1 2>/dev/null && return 0; sleep 2; done; return 1; };
w logs/duo_host.log 'DIGEST A' && sleep 3 && '$G' --path . -- --join 127.0.0.1:24635 --nosave --yard --shot ext_farm_hens_friend --name Friend --farm-quit --window 0,0,1280,720 --quit-after-sec 600 < /dev/null > logs/duo_friend.log 2>&1;
w logs/duob_host.log 'DIGEST A' && sleep 3 && '$G' --path . -- --join 127.0.0.1:24635 --nosave --yard --shot ext_farm_big_friend --name Friend --farm-quit --window 0,0,1280,720 --quit-after-sec 300 < /dev/null > logs/duob_friend.log 2>&1;
w logs/flow_host.log 'hosting' && sleep 3 && '$G' --headless --path . -- --join 127.0.0.1:24635 --flow-test --name Flow --nosave --quit-after-sec 300 < /dev/null > logs/flow_client.log 2>&1"
$Q bash -c "$HOST" < /dev/null > logs/pairs_host.log 2>&1 &
sleep 3
$Q bash -c "$FRIEND" < /dev/null > logs/pairs_friend.log 2>&1
wait
for pair in "duo_host duo_friend" "duob_host duob_friend"; do
  set -- $pair
  H=logs/$1.log; F=logs/$2.log
  grep -E "\[farm\] (FAIL|HENS DONE)" $H $F
  echo "passes: host $(grep -c '\[farm\] PASS' $H) friend $(grep -c '\[farm\] PASS' $F)"
  a_host=$(grep "DIGEST A " $H | head -1 | sed 's/.*DIGEST A //')
  a_friend=$(grep "DIGEST A " $F | head -1 | sed 's/.*DIGEST A //')
  [ -n "$a_host" ] && [ "$a_host" = "$a_friend" ] && echo "LATE JOIN DIGEST: same on both PCs" || echo "LATE JOIN DIGEST: DIFFERENT"
  e_friend=$(grep "DIGEST END " $F | tail -1 | sed 's/.*DIGEST END //')
  if [ -n "$e_friend" ] && grep -F -q "DIGEST T $e_friend" $H; then echo "END DIGEST: same on both PCs"; else echo "END DIGEST: DIFFERENT"; fi
done
grep -E "\[flow\] (DONE|FAIL)" logs/flow_client.log | tail -12
for f in logs/duo_host.log logs/duo_friend.log logs/duob_host.log logs/duob_friend.log logs/flow_host.log logs/flow_client.log; do
  echo "== errors in $f: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f)"; grep -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f | sort | uniq -c | head -6
done
