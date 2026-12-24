#!/bin/bash
# Farm seat: start the friend of a two-player check once the host (already in the queue) has built its world
# and printed "DIGEST A"; then show the results. usage: tools/farm_friend.sh duo|duob [then...]
# Afterwards it runs "tools/farm_check.sh batch <then...>" if steps are given.
cd /e/rg-wt/farm || exit 1
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
Q="bash /e/rg-wt/gslot.sh farm"
which="$1"
shift
if [ "$which" = "duo" ]; then H=logs/duo_host.log; F=logs/duo_friend.log; SHOT=ext_farm_hens_friend; SEC=600
else H=logs/duob_host.log; F=logs/duob_friend.log; SHOT=ext_farm_big_friend; SEC=240; fi
# queued right away (so the friend stands in line just behind the host); inside its slot it waits for the host
# after the friend, the same slot runs the batch steps given (one copy at a time: unit, big, save ...)
$Q bash -c "for i in \$(seq 1 900); do grep -q 'DIGEST A' $H 2>/dev/null && break; sleep 2; done; sleep 3; '$G' --path . -- --join 127.0.0.1:24634 --nosave --yard --shot $SHOT --name Friend --window 0,0,1280,720 --quit-after-sec $SEC; bash tools/farm_batch.sh $*" < /dev/null > $F 2>&1
# the host stops by itself once everything is home; give it a moment
for i in $(seq 1 120); do grep -q "HENS DONE" $H 2>/dev/null && break; sleep 2; done
grep -E "\[farm\] (FAIL|HENS DONE)" $H $F
echo "passes: host $(grep -c '\[farm\] PASS' $H) friend $(grep -c '\[farm\] PASS' $F)"
a_host=$(grep "DIGEST A " $H | head -1 | sed 's/.*DIGEST A //')
a_friend=$(grep "DIGEST A " $F | head -1 | sed 's/.*DIGEST A //')
[ -n "$a_host" ] && [ "$a_host" = "$a_friend" ] && echo "LATE JOIN DIGEST: same on both PCs" || { echo "LATE JOIN DIGEST: DIFFERENT"; echo " host:   $a_host"; echo " friend: $a_friend"; }
e_friend=$(grep "DIGEST END " $F | tail -1 | sed 's/.*DIGEST END //')
if [ -n "$e_friend" ] && grep -F -q "DIGEST T $e_friend" $H; then echo "END DIGEST: same on both PCs"; else echo "END DIGEST: DIFFERENT"; echo " friend: $e_friend"; echo " host:   $(grep 'DIGEST T ' $H | tail -1 | sed 's/.*DIGEST T //')"; fi
for f in $H $F; do echo "== errors in $f: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f)"; grep -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f | sort | uniq -c | head -8; done
for st in "$@"; do
  case "$st" in
    unit) grep -E "TESTS PASSED|TESTS FAILED|FAIL" logs/unit.log | head -20 ;;
    *) grep -E "\[farm\] (FAIL|HENS DONE)" logs/$st.log; echo "$st passes: $(grep -c '\[farm\] PASS' logs/$st.log)" ;;
  esac
  echo "== errors in logs/$st.log: $(grep -c -E 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' logs/$st.log)"
done
