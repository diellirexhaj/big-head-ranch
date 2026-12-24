#!/bin/bash
# Haul seat: one batch in two queue slots.
#   host slot:   import -> host tour in the test yard (hitch, ramp, pigs led into the trailer, bends, reverse,
#                unhitch, re-hitch, save/load, wheelbarrow, dealer) -> the new map: Sleighway Motors and the
#                showroom, then Grandpa's pickup with a stock trailer on the real roads, ranch -> livestock
#                market -> back -> unit tests
#   friend slot: waits for "[haul] HOST READY" -> friend tour (joins LATE: watches, checks the angle, ramp by E)
# usage: tools/haul_pair.sh [port]
cd "/e/rg-wt/haul" || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
PORT=${1:-24636}
FP=$((PORT + 1))
mkdir -p logs
rm -f logs/pair_host.log logs/pair_friend.log logs/lot.log logs/road.log logs/unit.log logs/friend_done logs/unit_import.log
cat > logs/pair_host.sh <<EOS
cd "/e/rg-wt/haul"
"$G" --headless --path . --import < /dev/null > logs/pair_import.log 2>&1
if grep -q -E "Parse Error" logs/pair_import.log; then echo "[haul] DONE fails=compile" > logs/pair_host.log; exit 1; fi
"$G" --path . --log-file logs/pair_host.log -- --host --port $PORT --new --nosave --yard --name Host --window 0,0,1280,720 --shot ext_haul_host --quit-after-sec 420 < /dev/null
"$G" --path . --log-file logs/road.log -- --host --port $((PORT + 1)) --new --nosave --newmap --name Host --window 0,0,1280,720 --shot ext_haul_road --quit-after-sec 420 < /dev/null
for i in \$(seq 1 200); do [ -e logs/friend_done ] && break; sleep 2; done
echo "unit tests on \$(git branch --show-current) \$(git log --format=%h -1)" > logs/unit_branch.txt
"$G" --headless --path . res://tests/test_runner.tscn < /dev/null > logs/unit.log 2>&1
EOS
cat > logs/pair_friend.sh <<EOS
cd "/e/rg-wt/haul"
for i in \$(seq 1 300); do grep -q -E "HOST READY|DONE fails" logs/pair_host.log 2>/dev/null && break; sleep 2; done
if ! grep -q "DONE fails=compile" logs/pair_host.log 2>/dev/null; then
  "$G" --path . --log-file logs/pair_friend.log -- --join 127.0.0.1:$PORT --yard --name Friend --nosave --window 640,60,1280,720 --shot ext_haul_friend --quit-after-sec 240 < /dev/null
fi
touch logs/friend_done
EOS
bash /e/rg-wt/gslot.sh haul bash logs/pair_host.sh > logs/pair_host.out 2>&1 &
HP=$!
sleep 3
bash /e/rg-wt/gslot.sh haul bash logs/pair_friend.sh > logs/pair_friend.out 2>&1
wait $HP
echo "== import"; grep -E "Parse Error|SCRIPT ERROR" logs/pair_import.log logs/unit_import.log | head -10
echo "== host"; grep -E "\[haul\]" logs/pair_host.log | tail -80
echo "== friend"; grep -E "\[haul\]" logs/pair_friend.log | tail -30
echo "== road"; grep -E "\[haul\]" logs/road.log | tail -20
echo "== unit"; cat logs/unit_branch.txt; grep -E "TESTS PASSED|TESTS FAILED|FAIL" logs/unit.log | head -20
echo "== errors"; grep -E "SCRIPT ERROR|Parse Error|Failed to load|ERROR" logs/pair_host.log logs/pair_friend.log logs/lot.log | head -30
